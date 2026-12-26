extends Node3D
## Game flow: loading, showroom menu, countdown, driving, pause, results. Builds everything in code.

signal state_changed(state: int)

enum State { LOADING, MENU, COUNTDOWN, DRIVING, PAUSED, RESULTS }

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
const Worlds := preload("res://game/worlds.gd")
const RoadMap := preload("res://ui/road_map.gd")
## A world that reports no progress for this long, over this many frames, has failed.
const STALL_MS := 15000
const STALL_FRAMES := 300

var state := State.LOADING
var trial := false
## Free Roam: an open world without a clock.
var roam := false
var world_id := ""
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
var _surface_off := false
var _open := 1.0
var _is_open := false
var _places: Array[Dictionary] = []
var _dev: Node
var _progress_ms := 0
var _failed := false
## Free Roam: where the car last got away from, and how long each way out has been tried since.
var _held_at := Vector3.ZERO
var _tried_ahead := 0.0
var _tried_back := 0.0
var _facing := Vector3.FORWARD
## Closest road (Free Roam) or place on the route (otherwise), looked up when _road_tick runs out.
var _road := {}
var _road_tick := 0
var _reset_ms := 0
## Time Trial in an open world: last distance at which the car was on the route.
var _route_s := 0.0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	get_tree().paused = false
	DriveInput.register_actions() # events can arrive while the first world still loads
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
	if OS.is_debug_build():
		_dev = (load("res://game/dev_stats.gd") as GDScript).new()
		add_child(_dev)
	add_child(quality)
	_sim.process_mode = PROCESS_MODE_PAUSABLE
	add_child(_sim)
	if not await _fetch([CAR, VISUAL], 0.0, 0.3, "Loading the car"):
		screens.set_progress(0.0, "Something is missing from this install. Reinstall the game.")
		return
	_mark("resources")
	var id: String = Settings.values["world"]
	var notice := ""
	if Settings.values["world_loading"] == id and id != "coast":
		# The app closed while this world was loading, most likely out of memory: do not walk into that again.
		notice = "%s did not finish loading last time, so you are back on the coast." % Worlds.find(id).get("name", "That world")
		id = "coast"
	notice += await _open_world(id)
	if world == null:
		return
	quality.start()
	# Held so that dropping a tier or entering the cockpit never reads from storage mid-drive.
	for i in Settings.tier + 1:
		_kept.append(load(visual.MODELS[i]))
	_kept.append(load("res://car/car_cockpit.glb"))
	await _warm_up()
	if _dev:
		_dev.car = car
	print("Loaded in %d ms, tier %d, %s" % [Time.get_ticks_msec() - t0, Settings.tier, RenderingServer.get_video_adapter_name()])
	to_menu()
	screens.notice(notice)

func _mark(stage: String) -> void:
	if _dev:
		_dev.mark(stage)

## Loads files in the background, moving the bar from `from` to `to`. False when one is missing or broken.
func _fetch(paths: Array[String], from: float, to: float, text: String) -> bool:
	for p in paths:
		if not ResourceLoader.exists(p) or ResourceLoader.load_threaded_request(p) != OK:
			push_error("Could not load " + p)
			return false
	while true:
		var busy := false
		var sum := 0.0
		for p in paths:
			var pr := []
			var st := ResourceLoader.load_threaded_get_status(p, pr)
			sum += pr[0] if not pr.is_empty() else 0.0
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				busy = true
			elif st != ResourceLoader.THREAD_LOAD_LOADED:
				push_error("Could not load " + p)
				return false
		screens.set_progress(lerpf(from, to, sum / paths.size()), text)
		if not busy:
			break
		await get_tree().process_frame
	return true

## Everything that is built once and then kept for every world.
func _make_car() -> void:
	car = (ResourceLoader.load_threaded_get(CAR) as PackedScene).instantiate() as RigidBody3D
	_sim.add_child(car)
	visual = (ResourceLoader.load_threaded_get(VISUAL) as PackedScene).instantiate()
	car.add_child(visual)
	car.controls_locked = true
	_sim.add_child(effects)
	effects.setup(car)
	_sim.add_child(ghost)
	_sim.add_child(input)
	_sim.add_child(camera)
	camera.setup(car, visual)
	camera.make_current()
	add_child(audio)
	audio.setup(car, effects)
	input.car = car
	input.touch = touch
	hud.setup(car, timer)
	_wire()
	var colors: Array[Color] = []
	for i in visual.paint_names().size():
		colors.append(visual.paint_color(i))
	screens.build(visual.paint_names(), colors, Worlds.list())
	visual.set_paint(clampi(Settings.values["paint"], 0, visual.paint_names().size() - 1))
	_apply_options()

## Draws everything once behind the loading screen, so no shader compiles mid-corner.
func _warm_up() -> void:
	screens.set_progress(0.95, "Warming up")
	_mark("car+ui")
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
	_mark("warmup")

# --- worlds ----------------------------------------------------------------------------------------------

## From the menu: swaps the world and comes back to the menu. Car, HUD and sound are kept.
func switch_world(id: String) -> void:
	if state != State.MENU:
		return
	if id == world_id:
		screens.open("menu")
		return
	_set_state(State.LOADING)
	screens.set_progress(0.0, "Loading")
	screens.open("loading")
	# Let the loading screen appear before the work starts.
	await get_tree().process_frame
	await get_tree().process_frame
	var notice := await _open_world(id)
	if world == null:
		return
	await quality.rebuild_buffers()
	await _warm_up()
	to_menu()
	screens.notice(notice)

## Frees the current world and opens another, or the coast when that fails. Returns a message for the player, or "".
func _open_world(id: String) -> String:
	await _free_world()
	var entry := Worlds.find(id)
	var notice := ""
	Settings.set_value("world_loading", id)
	var w: Node3D = await _build_world(entry) if not entry.is_empty() else null
	if w == null and id != "coast":
		notice = "%s could not be opened, so you are back on the coast." % entry.get("name", "That world")
		push_warning(notice)
		entry = Worlds.find("coast")
		w = await _build_world(entry)
	if w == null:
		screens.set_progress(0.0, "Something is missing from this install. Reinstall the game.")
		return notice
	Settings.set_value("world_loading", "")
	_enter_world(w, entry)
	return notice

func _free_world() -> void:
	if world == null:
		return
	var old := world
	world = null
	_places.clear()
	_road = {}
	ghost.visible = false
	effects.clear()
	# Out of the physics space: there is nothing left to stand on.
	car.process_mode = PROCESS_MODE_DISABLED
	hud.set_world(PackedVector2Array())
	screens.world_map().set_world(null, null, Rect2(), PackedVector2Array())
	_sim.remove_child(old)
	old.queue_free()
	# Its memory must be back before the next world asks for some.
	old = null
	for i in 3:
		await get_tree().process_frame

func _build_world(entry: Dictionary) -> Node3D:
	if not await _fetch([Worlds.file(entry)], 0.3, 0.4, "Loading " + entry.name):
		return null
	# Held until the world is built, so that it finds the file in memory.
	var held := ResourceLoader.load_threaded_get(Worlds.file(entry))
	var w := Worlds.make(entry)
	if w == null or not w.has_method("build"):
		if w:
			w.free()
		return null
	_built = false
	_failed = false
	_progress_ms = Time.get_ticks_msec()
	w.connect("built", func() -> void: _built = true)
	if w.has_signal("failed"):
		w.connect("failed", func(_why: String = "") -> void: _failed = true)
	var idle := [0]
	w.connect("progress", func(p: float) -> void:
		_progress_ms = Time.get_ticks_msec()
		idle[0] = 0
		screens.set_progress(0.4 + 0.5 * p, "Building " + str(entry.name))
		_mark("world %.2f" % p))
	_sim.add_child(w)
	if w.has_method("set_quality"):
		w.call("set_quality", Settings.tier)
	# Not awaited: a script error inside build() would never come back.
	var going: Variant = w.call("build")
	while not _built and not _failed:
		await get_tree().process_frame
		idle[0] += 1
		if (going == null and idle[0] > 5) or (idle[0] > STALL_FRAMES and Time.get_ticks_msec() - _progress_ms > STALL_MS):
			_failed = true
	if _failed or w.get("track_length") == null or float(w.get("track_length")) < 100.0:
		push_error("World %s did not build" % entry.id)
		_sim.remove_child(w)
		w.queue_free()
		await get_tree().process_frame
		return null
	held = null
	return w

func _enter_world(w: Node3D, entry: Dictionary) -> void:
	world = w
	world_id = entry.id
	_is_open = world.has_method("is_open") and world.is_open()
	if car == null:
		_make_car()
	car.process_mode = PROCESS_MODE_INHERIT
	car.controls_locked = true
	_move_car(world.spawn_transform())
	Settings.set_value("world", world_id)
	effects.set_ground(str(entry.get("dust", "")))
	var far: Variant = world.get("CAMERA_FAR")
	camera.far = float(far) if far != null else 12000.0
	timer.setup(world.track_length)
	_load_best()
	var names: PackedStringArray = world.time_names()
	var place_names := PackedStringArray()
	if _is_open:
		_places.assign(world.places())
		var spots := PackedVector2Array()
		for p in _places:
			place_names.append(str(p.name))
			var at: Vector3 = (p.transform as Transform3D).origin
			spots.append(Vector2(at.x, at.z))
		var lines: Array[PackedVector2Array] = []
		lines.assign(world.map_lines())
		var loop: PackedVector2Array = world.minimap_points()
		if loop.size() > 2:
			loop.append(loop[0])
		var ui := Screens.UI
		var route := RoadMap.build([loop], ui.ACCENT, ui.INK)
		hud.set_world(loop, RoadMap.build(lines, ui.TEXT, ui.INK, spots, ui.ACCENT), route)
		var box := Rect2()
		for l in lines:
			for q in l:
				box = box.expand(q) if box.has_area() else Rect2(q, Vector2.ONE)
		screens.world_map().set_world(RoadMap.build(lines, ui.TEXT, ui.INK), route, box if box.has_area() else world.map_bounds(), spots)
	else:
		hud.set_world(world.minimap_points())
	screens.set_world(entry, names, _is_open, place_names)
	_set_time(clampi(Settings.time_of(world_id, Worlds.default_time(entry, names)), 0, names.size() - 1))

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
	screens.world_picked.connect(switch_world)
	screens.travel_requested.connect(travel)
	screens.map_opened.connect(_show_on_map)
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
	if world:
		world.set_quality(t)
	visual.set_quality(t)
	effects.set_tier(t)

func _set_time(i: int) -> void:
	world.set_time_of_day(i)
	visual.set_headlights(world.is_dark())
	visual.set_night(world.get("sun") != null and (world.time_names()[i] as String) == "Night")
	visual.refresh_ground_light()
	# TOD is a constant on the coast and may be a variable on an open world; get() reads both.
	var tod: Variant = world.get("TOD")
	if tod is Array and i < (tod as Array).size():
		effects.set_light(tod[i], world.sun.global_basis.z)

func _apply_options() -> void:
	car.auto_gears = Settings.values["auto_gears"]
	car.abs_on = Settings.values["abs"]
	car.tc_on = Settings.values["tc"]
	car.esc_on = Settings.values["esc"]
	camera.shake_on = Settings.values["camera_shake"]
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
	camera.showroom = s == State.MENU or s == State.LOADING
	camera.ui_shift = 0.27 if s == State.MENU else 0.0
	state_changed.emit(s)

func to_menu() -> void:
	audio.stop_engine()
	car.controls_locked = true
	ghost.visible = false
	hud.set_rival(Vector3.ZERO, false)
	effects.clear()
	_move_car(world.spawn_transform())
	screens.open("menu")
	_set_state(State.MENU)

func start_drive(mode: String) -> void:
	if world == null or state == State.LOADING:
		return
	trial = mode == "trial"
	roam = _is_open and not trial
	screens.set_trial(trial)
	timer.restart()
	ghost.begin()
	ghost.visible = false
	effects.clear()
	car.controls_locked = true
	_move_car(world.spawn_transform())
	_s = world.track_position(car.global_position).s
	_route_s = _s
	_forget_held()
	hud.set_timing(trial)
	hud.set_rival(Vector3.ZERO, false)
	_stuck = 0.0
	_count_t = 0.0
	_lights = -1
	camera.look_back = false
	if roam:
		# No clock, so nothing to wait for.
		screens.open("")
		car.controls_locked = false
		_set_state(State.DRIVING)
	else:
		screens.open("countdown")
		screens.set_lights(0)
		_set_state(State.COUNTDOWN)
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
	if roam:
		# Straight after a reset that did not help, the start is the one place known to be good.
		var again: bool = Time.get_ticks_msec() - _reset_ms < 1500 and world.is_out_of_world(car.global_position)
		_reset_ms = Time.get_ticks_msec()
		_put_car(world.spawn_transform() if again else world.road_transform(car.global_position, _facing))
	else:
		_move_car(world.respawn_transform(_route_s if _is_open else _s))
		_s = world.track_position(car.global_position).s
		timer.teleported(_s)
		_road_tick = 0
		camera.snap()
		_stuck = 0.0
	hud.message("Back on the road", 1.2)

## Every jump goes through here, so that an open world has the solid things around the new place ready in time.
func _move_car(t: Transform3D) -> void:
	if world.has_method("focus_at"):
		world.focus_at(t.origin)
	car.reset_to(t)

func _put_car(t: Transform3D) -> void:
	_move_car(t)
	effects.clear()
	camera.snap()
	_stuck = 0.0
	_forget_held()

func _forget_held() -> void:
	_held_at = car.global_position
	_facing = -car.global_basis.z
	_tried_ahead = 0.0
	_tried_back = 0.0
	_road_tick = 0
	_road = {}

## Quick travel from the pause menu, Free Roam only: a jump would ruin a lap.
func travel(i: int) -> void:
	if not roam or state != State.PAUSED or i < 0 or i >= _places.size():
		return
	_put_car(_places[i].transform)
	resume()
	hud.message(str(_places[i].name), 2.0)

func _show_on_map() -> void:
	var xf := car.global_transform
	screens.world_map().show_car(Transform2D(atan2(-xf.basis.z.x, xf.basis.z.z), Vector2(xf.origin.x, xf.origin.z)), trial, roam)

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
	if state != State.LOADING and event.is_action_pressed("dr_pause"): # the actions are registered while loading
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
	if roam:
		_roam_step(dt)
		return
	# Far off the route the search covers all of it, so a few times a second has to do.
	_road_tick -= 1
	if _road_tick <= 0 or not _is_open or absf(_road.lateral) < 25.0:
		_road_tick = 8
		_road = world.track_position(car.global_position, _s)
	var at := _road
	_s = at.s
	effects.road_lateral = at.lateral
	effects.road_half = at.width * 0.5
	_open = move_toward(_open, 0.0 if world.in_tunnel(car.global_position) else 1.0, dt * 2.0)
	effects.set_open(_open)
	var off := true
	for w: RefCounted in car.wheels:
		if not w.grounded or w.surface <= 1:
			off = false
			break
	if _is_open:
		# Other roads of the network are asphalt too, so the route itself has to be the limit.
		var beside: float = absf(at.lateral) - at.width * 0.5
		off = off or beside > 2.5
		if beside < 0.0:
			_route_s = _s
		elif beside > 12.0 and not timer.wrong_way:
			hud.message("Off the route", 0.4, Screens.UI.ACCENT)
	timer.step(_s, car.speed, off, dt)
	if trial and timer.running:
		ghost.record(timer.lap_time, car.global_transform)
	if timer.wrong_way:
		hud.message("Wrong way", 0.4, Color("ff5245"))
	# Stranded: on its roof, below the world, or beached with the throttle open.
	var flipped: bool = car.global_basis.y.y < 0.35 and car.speed < 3.0
	var beached: bool = car.throttle > 0.5 and car.speed < 0.6 and off
	_stuck = _stuck + dt if flipped or beached else 0.0
	if _stuck > 2.2 or _lost(at):
		reset_to_road()

## Free Roam. Being off the road is normal here: only a car that really cannot go on is put back.
func _roam_step(dt: float) -> void:
	var p := car.global_position
	var b := car.global_basis
	if b.y.y > 0.5:
		_facing = -b.z
	_road_tick -= 1
	if _road_tick <= 0:
		_road_tick = 8
		_road = world.nearest_road(p)
	if _road.is_empty():
		effects.road_half = 0.0
	else:
		# The road's direction as the car drives it, so that + is always to the car's right.
		var d: Vector3 = _road.dir
		var away: Vector3 = p - _road.pos
		effects.road_lateral = (away.z * d.x - away.x * d.z) * (1.0 if d.dot(b.z) < 0.0 else -1.0)
		effects.road_half = float(_road.width) * 0.5
	_open = move_toward(_open, 0.0 if world.in_tunnel(p) else 1.0, dt * 2.0)
	effects.set_open(_open)
	_stuck = _stuck + dt if b.y.y < 0.35 and car.speed < 3.0 else 0.0
	if _stuck > 2.2 or world.is_out_of_world(p):
		reset_to_road()
		return
	# Unable to move: both ways out were tried in earnest and the car is still where it was.
	if p.distance_squared_to(_held_at) > 2.25:
		_held_at = p
		_tried_ahead = 0.0
		_tried_back = 0.0
		return
	if car.handbrake > 0.1 or minf(car.throttle, car.brake) > 0.1:
		return
	# The automatic gearbox uses the brake pedal to go backwards.
	if car.gear < 0 and maxf(car.throttle, car.brake) > 0.5:
		_tried_back += dt
	elif car.gear > 0 and car.throttle > 0.5:
		_tried_ahead += dt
	if _tried_ahead > 1.5 and _tried_back > 1.5:
		reset_to_road()
	elif _tried_ahead + _tried_back > 4.0:
		hud.message("Stuck? Reverse, or press reset", 0.4)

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
	Settings.set_best_of(world_id, timer.best_time)
	var f := FileAccess.open(Settings.lap_file(world_id), FileAccess.WRITE)
	if f:
		f.store_var({"v": 1, "length": world.track_length, "time": timer.best_time, "splits": timer.best_splits, "trace": timer.best_trace, "ghost": ghost.playback})

func _load_best() -> void:
	timer.set_best(0.0, PackedFloat32Array([0, 0, 0]), PackedFloat32Array())
	ghost.playback = PackedFloat32Array()
	var f := FileAccess.open(Settings.lap_file(world_id), FileAccess.READ)
	var d: Variant = f.get_var() if f else null
	if d is Dictionary and d.get("v") == 1 and absf(float(d.length) - world.track_length) < 1.0:
		timer.set_best(d.time, d.splits, d.trace)
		ghost.playback = d.ghost
	elif Settings.best_of(world_id) > 0.0:
		Settings.set_best_of(world_id, 0.0) # the circuit changed or the lap file is gone
