extends Node3D
## Game flow: loading, showroom menu, countdown, driving, pause, results. Builds everything in code.

signal state_changed(state: int)

enum State { LOADING, MENU, COUNTDOWN, DRIVING, PAUSED, RESULTS }

const WORLD := "res://world/world.tscn"
const CAR := "res://vehicle/vehicle.tscn"
const VISUAL := "res://car/car_visual.tscn"
const LapTimer := preload("res://game/lap_timer.gd")
const Ghost := preload("res://game/ghost.gd")
const CameraRig := preload("res://game/camera_rig.gd")
const DriveInput := preload("res://game/drive_input.gd")
const Effects := preload("res://game/effects.gd")
const Quality := preload("res://game/quality.gd")
const CarAudio := preload("res://audio/car_audio.gd")
const Hud := preload("res://ui/hud.gd")
const Touch := preload("res://ui/touch_controls.gd")
const Screens := preload("res://ui/screens.gd")

var state := State.LOADING
var trial := false
var world: Node3D
var car: RigidBody3D
var visual: Node3D
var timer := LapTimer.new()
var ghost: Node3D = Ghost.new()
var camera: Camera3D = CameraRig.new()
var input: Node = DriveInput.new()
var effects: Node3D = Effects.new()
var quality: Node = Quality.new()
var audio: Node = CarAudio.new()
var hud: Control = Hud.new()
var touch: Control = Touch.new()
var screens: Control = Screens.new()
## Show touch controls even without a touch screen (tests, screenshots).
var force_touch := false

var _sim := Node3D.new()
var _kept: Array[Resource] = []
var _s := 0.0
var _count_t := 0.0
var _lights := -1
var _built := false
var _stuck := 0.0
var _go_t := 0.0
var _was_wrong := false
var _surface_off := false

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	get_tree().paused = false
	for q: Array in [[hud, 1], [touch, 2], [screens, 3]]:
		var l := CanvasLayer.new()
		l.layer = q[1]
		add_child(l)
		l.add_child(q[0])
	hud.visible = false
	touch.visible = false
	hud.process_mode = PROCESS_MODE_PAUSABLE
	screens.open("loading")
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_keep_on(true)
	_load.call_deferred()

func _load() -> void:
	var t0 := Time.get_ticks_msec()
	await get_tree().process_frame
	await get_tree().process_frame
	var dev: Node = null
	if OS.is_debug_build():
		dev = (load("res://game/dev_stats.gd") as GDScript).new()
		add_child(dev)
	add_child(quality)
	_sim.process_mode = PROCESS_MODE_PAUSABLE
	add_child(_sim)
	var paths: Array[String] = [CAR, VISUAL, WORLD]
	for p in paths:
		ResourceLoader.load_threaded_request(p)
	var ready := false
	while not ready:
		ready = true
		var sum := 0.0
		for p in paths:
			var pr := []
			var st := ResourceLoader.load_threaded_get_status(p, pr)
			sum += pr[0]
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				ready = false
			elif st != ResourceLoader.THREAD_LOAD_LOADED:
				push_error("Could not load " + p)
				screens.set_progress(0.0, "Something is missing from this install. Reinstall the game.")
				return
		screens.set_progress(0.4 * sum / paths.size(), "Loading car and coast")
		await get_tree().process_frame
	if dev:
		dev.mark("resources")
	world = (ResourceLoader.load_threaded_get(WORLD) as PackedScene).instantiate()
	_sim.add_child(world)
	world.connect("progress", func(p: float) -> void: 
		screens.set_progress(0.4 + 0.5 * p, "Building the circuit")
		if dev:
			dev.mark("world %.2f" % p))
	world.connect("built", func() -> void: _built = true)
	@warning_ignore("redundant_await")
	await world.build()
	while not _built:
		await get_tree().process_frame
	car = (ResourceLoader.load_threaded_get(CAR) as PackedScene).instantiate() as RigidBody3D
	_sim.add_child(car)
	visual = (ResourceLoader.load_threaded_get(VISUAL) as PackedScene).instantiate()
	car.add_child(visual)
	car.controls_locked = true
	car.reset_to(world.spawn_transform())
	_sim.add_child(effects)
	effects.setup(car)
	_sim.add_child(ghost)
	_sim.add_child(input)
	_sim.add_child(camera)
	camera.setup(car, visual)
	camera.make_current()
	add_child(audio)
	audio.setup(car, effects)
	timer.setup(world.track_length)
	_load_best()
	input.car = car
	input.touch = touch
	hud.setup(car, timer, world.minimap_points())
	_wire()
	var colors: Array[Color] = []
	for i in visual.paint_names().size():
		colors.append(visual.paint_color(i))
	screens.build(visual.paint_names(), world.time_names(), colors)
	visual.set_paint(clampi(Settings.values["paint"], 0, visual.paint_names().size() - 1))
	_set_time(clampi(Settings.values["time"], 0, world.time_names().size() - 1))
	_apply_options()
	quality.start()
	# Held so that dropping a tier or entering the cockpit never reads from storage mid-drive.
	for i in Settings.tier + 1:
		_kept.append(load(visual.MODELS[i]))
	_kept.append(load("res://car/car_cockpit.glb"))
	# Draw everything once behind the loading screen, so no shader compiles mid-corner.
	screens.set_progress(0.95, "Warming up")
	if dev:
		dev.mark("car+ui")
	camera.showroom = true
	ghost.global_transform = car.global_transform
	ghost.visible = true
	effects.prewarm(car.global_position + Vector3.UP)
	visual.auto_cockpit = false
	for i in 6:
		visual.set_cockpit_view(i < 3)
		await get_tree().process_frame
	visual.auto_cockpit = true
	ghost.visible = false
	effects.clear()
	screens.set_progress(1.0, "Ready")
	if dev:
		dev.mark("warmup")
		dev.car = car
	print("Loaded in %d ms, tier %d, %s" % [Time.get_ticks_msec() - t0, Settings.tier, RenderingServer.get_video_adapter_name()])
	to_menu()

func _wire() -> void:
	screens.start_requested.connect(start_drive)
	screens.resume_requested.connect(resume)
	screens.restart_requested.connect(func() -> void: start_drive("trial" if trial else "free"))
	screens.menu_requested.connect(to_menu)
	screens.finish_requested.connect(finish)
	screens.reset_requested.connect(func() -> void:
		resume()
		reset_to_road())
	screens.paint_changed.connect(func(i: int) -> void: visual.set_paint(i))
	screens.time_changed.connect(_set_time)
	screens.click.connect(func() -> void: audio.ui("ui_tick"))
	touch.shift_pressed.connect(input.shift)
	for src: Object in [touch, input]:
		src.connect("camera_pressed", _next_camera)
		src.connect("reset_pressed", reset_to_road)
		src.connect("look_back_changed", func(on: bool) -> void: camera.look_back = on)
	touch.pause_pressed.connect(pause)
	timer.lap_started.connect(func() -> void: ghost.begin())
	timer.lap_finished.connect(_on_lap)
	timer.sector_done.connect(func(_i: int, _t: float, _d: float) -> void:
		if trial:
			audio.ui("ui_ok"))
	quality.tier_changed.connect(_on_tier)
	Settings.changed.connect(func(_k: String) -> void: _apply_options())
	car.connect("impact", func(strength: float, _at: Vector3) -> void:
		if strength > 0.7:
			camera.kick(clampf(strength / 9.0, 0.1, 0.9)))

func _on_tier(t: int) -> void:
	world.set_quality(t)
	visual.set_quality(t)
	effects.set_tier(t)

func _set_time(i: int) -> void:
	world.set_time_of_day(i)
	visual.set_headlights(world.is_dark())
	visual.refresh_ground_light()
	effects.set_dark(world.is_dark())

func _apply_options() -> void:
	car.auto_gears = Settings.values["auto_gears"]
	car.abs_on = Settings.values["abs"]
	car.tc_on = Settings.values["tc"]
	car.esc_on = Settings.values["esc"]
	camera.view = clampi(Settings.values["camera"], 0, 3)
	if touch.mode != Settings.values["control"] or touch.manual == Settings.values["auto_gears"]:
		touch.layout()

func _set_state(s: State) -> void:
	state = s
	get_tree().paused = s == State.PAUSED or s == State.RESULTS
	var on_road := s == State.COUNTDOWN or s == State.DRIVING
	hud.visible = on_road
	touch.visible = on_road and (force_touch or DisplayServer.is_touchscreen_available() or OS.has_feature("mobile"))
	hud.right_limit = touch.top_row_left() if touch.visible else 1e6
	hud.layout()
	input.active = s == State.DRIVING
	quality.active = s == State.DRIVING
	if not input.active:
		input.clear()
	camera.showroom = s == State.MENU
	camera.ui_shift = 0.27 if s == State.MENU else 0.0
	state_changed.emit(s)

func to_menu() -> void:
	audio.stop_engine()
	car.controls_locked = true
	ghost.visible = false
	hud.set_rival(Vector3.ZERO, false)
	effects.clear()
	car.reset_to(world.spawn_transform())
	screens.open("menu")
	_set_state(State.MENU)

func start_drive(mode: String) -> void:
	trial = mode == "trial"
	screens.set_trial(trial)
	timer.restart()
	ghost.begin()
	ghost.visible = false
	effects.clear()
	car.controls_locked = true
	car.reset_to(world.spawn_transform())
	_s = world.track_position(car.global_position).s
	hud.set_timing(trial)
	hud.set_rival(Vector3.ZERO, false)
	_stuck = 0.0
	_count_t = 0.0
	_lights = -1
	screens.open("countdown")
	screens.set_lights(0)
	_set_state(State.COUNTDOWN)
	camera.look_back = false
	camera.snap()
	audio.start_engine()

func pause() -> void:
	if state == State.DRIVING or state == State.COUNTDOWN:
		_resume_to = state
		touch.release_all()
		screens.open("pause")
		_set_state(State.PAUSED)

var _resume_to := State.DRIVING

func resume() -> void:
	if state != State.PAUSED:
		return
	screens.open("countdown" if _resume_to == State.COUNTDOWN else "")
	_set_state(_resume_to)

func finish() -> void:
	audio.stop_engine()
	screens.show_results(timer.laps, timer.best_time)
	_set_state(State.RESULTS)

func reset_to_road() -> void:
	if state != State.DRIVING:
		return
	car.reset_to(world.respawn_transform(_s))
	timer.teleported(world.track_position(car.global_position).s)
	camera.snap()
	_stuck = 0.0
	hud.message("Back on the road", 1.2)

func _next_camera() -> void:
	if state == State.DRIVING or state == State.COUNTDOWN:
		Settings.set_value("camera", (int(Settings.values["camera"]) + 1) % 4)
		camera.snap()
		hud.message(CameraRig.NAMES[camera.view], 1.0)
		audio.ui("ui_tick")

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			go_back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if OS.has_feature("mobile") or what == NOTIFICATION_APPLICATION_PAUSED:
				pause()
		NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			touch.release_all()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("dr_pause"):
		go_back()

## One step back, like Android expects: settings, then pause or resume, then leave the app from the menu.
func go_back() -> void:
	if state == State.LOADING or screens.go_back():
		return
	match state:
		State.DRIVING, State.COUNTDOWN:
			pause()
		State.PAUSED:
			resume()
		State.RESULTS:
			to_menu()
		State.MENU:
			get_tree().quit()

func _process(dt: float) -> void:
	if car == null or state == State.LOADING:
		return
	if state == State.MENU:
		visual.pose_showroom(-0.30, 0.4)
	else:
		visual.update_from(car, dt)
	audio.inside = move_toward(audio.inside, 1.0 if camera.view == 3 and state != State.MENU else 0.0, dt * 4.0)
	camera.set_roughness(effects.roughness)
	if state == State.COUNTDOWN:
		_countdown(dt)
	elif state == State.DRIVING:
		if _go_t > 0.0:
			_go_t -= dt
			if _go_t <= 0.0:
				screens.open("")
		if trial and timer.running and ghost.playback.size() > 0:
			ghost.show_at(timer.lap_time, car.global_position)
			hud.set_rival(ghost.global_position, ghost.visible)
		else:
			ghost.visible = false

func _countdown(dt: float) -> void:
	_count_t += minf(dt, 0.1)
	# Let drivers blip the throttle on the line, as controls_locked allows.
	car.throttle = maxf(Input.get_action_strength("dr_throttle"), touch.throttle)
	var n := clampi(int((_count_t - 0.4) / 0.55) + 1, 0, 5) if _count_t > 0.4 else 0
	if n != _lights:
		_lights = n
		screens.set_lights(n)
		if n > 0:
			audio.ui("light")
	if _count_t > 0.4 + 0.55 * 5.0 + 0.5:
		screens.set_lights(6)
		audio.ui("go")
		car.controls_locked = false
		_go_t = 0.9
		_set_state(State.DRIVING)
		timer.go(_s)

func _physics_process(dt: float) -> void:
	if state != State.DRIVING or get_tree().paused:
		return
	var at: Dictionary = world.track_position(car.global_position, _s)
	_s = at.s
	var off := true
	for w: RefCounted in car.wheels:
		if not w.grounded or w.surface <= 1:
			off = false
			break
	timer.step(_s, car.speed, off, dt)
	if trial and timer.running:
		ghost.record(timer.lap_time, car.global_transform)
	if timer.wrong_way != _was_wrong:
		_was_wrong = timer.wrong_way
	if timer.wrong_way:
		hud.message("Wrong way", 0.4, Color("ff5245"))
	# Stranded: on its roof, below the world, or beached with the throttle open.
	var flipped: bool = car.global_basis.y.y < 0.35 and car.speed < 3.0
	var beached: bool = car.throttle > 0.5 and car.speed < 0.6 and off
	_stuck = _stuck + dt if flipped or beached else 0.0
	if _stuck > 2.2 or _lost(at):
		reset_to_road()

## Fell off the map. A car near the road at road height never counts, e.g. in the tunnel under the hill.
func _lost(at: Dictionary) -> bool:
	if absf(at.lateral) < at.width * 1.5 and absf(car.global_position.y - world.respawn_transform(at.s).origin.y) < 6.0:
		return false
	return world.is_out_of_world(car.global_position)

func _on_lap(lap: Dictionary) -> void:
	if not trial:
		return
	if lap.best:
		ghost.keep_recording()
		_save_best()
		hud.message("Best lap  " + Screens.UI.lap_text(lap.time), 3.5, Color("3ddc84"))
	elif lap.valid:
		hud.message(Screens.UI.lap_text(lap.time) + "  " + Screens.UI.delta_text(lap.diff), 3.0)

func _save_best() -> void:
	Settings.set_value("best_lap", timer.best_time)
	var f := FileAccess.open(Settings.save_path("best_lap"), FileAccess.WRITE)
	if f:
		f.store_var({"v": 1, "length": world.track_length, "time": timer.best_time, "splits": timer.best_splits, "trace": timer.best_trace, "ghost": ghost.playback})

func _load_best() -> void:
	var f := FileAccess.open(Settings.save_path("best_lap"), FileAccess.READ)
	var d: Variant = f.get_var() if f else null
	if d is Dictionary and d.get("v") == 1 and absf(float(d.length) - world.track_length) < 1.0:
		timer.set_best(d.time, d.splits, d.trace)
		ghost.playback = d.ghost
	elif Settings.values["best_lap"] > 0.0:
		Settings.set_value("best_lap", 0.0) # the circuit changed or the lap file is gone
