extends Node3D
## Game flow: loading, showroom menu, countdown, driving, pause, results. Builds everything in code.

signal state_changed(state: int)

enum State { LOADING, MENU, COUNTDOWN, DRIVING, PAUSED, RESULTS }

const LapTimer := preload("res://game/lap_timer.gd")
const Ghost := preload("res://game/ghost.gd")
const CameraRig := preload("res://game/camera_rig.gd")
const DriveInput := preload("res://game/drive_input.gd")
const CarDirt := preload("res://game/car_dirt.gd")
const Effects := preload("res://game/effects.gd")
const Quality := preload("res://game/quality.gd")
const CarAudio := preload("res://audio/car_audio.gd")
const Hud := preload("res://ui/hud.gd")
const Touch := preload("res://ui/touch_controls.gd")
const Screens := preload("res://ui/screens.gd")
const Worlds := preload("res://game/worlds.gd")
const Vehicles := preload("res://vehicle/registry.gd")
const Stage := preload("res://game/world_stage.gd")
const ShaderWarmup := preload("res://game/shader_warmup.gd")
const ShaderPrep := preload("res://game/shader_prep.gd")
const GarageStock := preload("res://game/garage_stock.gd")
const Crossing := preload("res://game/crossing.gd")
const Race := preload("res://game/race.gd")
const RaceLine := preload("res://game/race_line.gd")
const Journeys := preload("res://game/journeys.gd")
const Journey := preload("res://game/journey.gd")
const Trip := preload("res://game/trip.gd")
const RoadMap := preload("res://ui/road_map.gd")
const Traffic := preload("res://game/traffic/traffic.gd")
const Passengers := preload("res://game/traffic/passengers.gd")
const GoalMarker := preload("res://game/goal_marker.gd")
const Atlas := preload("res://game/atlas.gd")
const Water := preload("res://game/water.gd")
## A world that reports no progress for this long, over this many frames, has failed.
const STALL_MS := 15000
const STALL_FRAMES := 300
## A fallen rider gets up once the slide is over, at the earliest and at the latest after this many seconds.
const FALL_MIN := 1.6
const FALL_MAX := 3.5
## The dirt on the car takes on the colour of the new ground over this many seconds after driving into another world.
const TINT_TIME := 25.0
## Seconds between crossing the line at the end of a race and the results.
const ROLL_OUT := 2.8

var state := State.LOADING
var trial := false
## Free Roam: an open world without a clock.
var roam := false
## The race going on, from the grid to leaving its results, else null.
var race: Race
## The journey going on, from its start to leaving its results, else null. It is a Free Roam with goals.
var journey: Journey
var world_id := ""
var world: Node3D
## The vehicle in use, whatever it is: its entry in vehicle/registry.gd, its body and its looks.
var vehicle := {}
var car: RigidBody3D
var visual: Node3D
var timer := LapTimer.new()
var ghost: Node3D = Ghost.new()
var camera: Camera3D = CameraRig.new()
var input: Node = DriveInput.new()
var effects: Node3D = Effects.new()
var dirt := CarDirt.new()
var water := Water.new()
var quality: Node = Quality.new()
## Drives from one world into the next.
var crossing: Node = Crossing.new()
## Gets the shaders of the other worlds ready in the menu.
var prep := ShaderPrep.new()
## Keeps all vehicles ready for the garage.
var stock := GarageStock.new()
var audio: Node = CarAudio.new()
var hud: Control = Hud.new()
var touch: Control = Touch.new()
var screens: Control = Screens.new()
## Show touch controls even without a touch screen (tests, screenshots).
var force_touch := false

var _sim := Node3D.new()
var _stage: Stage ## the room `world` is in
var _map := {} ## what the maps show of it, see Crossing.describe()
var _chores: Array[Callable] = [] ## left over from the last crossing, one per frame
var _tint_from := Color.WHITE
var _tint_to := Color.WHITE
var _tint_t := 0.0
var _kept: Array[Resource] = []
var _wanted := "" ## vehicle picked last in the garage
var _swapping := false
var _time_i := 0
var _can_fall := false
var _down_t := 0.0
var _s := 0.0
var _count_t := 0.0
var _lights := -1
var _built := false
var _stuck := 0.0
var _go_t := 0.0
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
var _mode := "free"
var _race_line: RaceLine ## of the present world
var _race_kept: Array[Resource] = []
var _over_t := 0.0
## The way to a point set on the map, in any mode, or null.
var trip: Trip
var _marker := GoalMarker.new()
var _riders := Passengers.new()
var traffic := Traffic.new()
var _marker_seen := -1
var _setting_off := false
## Time Trial in an open world: last distance at which the car was on the route.
var _route_s := 0.0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	OS.delta_smoothing = false # see _set_state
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
	screens.loading_for(str(Settings.values["world"]))
	screens.open("loading")
	if OS.has_feature("mobile"):
		DisplayServer.screen_set_keep_on(true)
	_load.call_deferred()

func _load() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var alone := FileAccess.file_exists("user://autopilot.json") or " ".join(OS.get_cmdline_user_args()).contains("autopilot=") # nobody there to tap
	if not Settings.values["welcomed"] and Settings.profile.is_empty() and DisplayServer.get_name() != "headless" and not (alone and OS.is_debug_build()):
		screens.open("welcome")
		await screens.welcome_done
		Settings.set_value("welcomed", true)
		screens.open("loading")
	var t0 := Time.get_ticks_msec()
	if OS.is_debug_build():
		_dev = (load("res://game/dev_stats.gd") as GDScript).new()
		add_child(_dev)
	add_child(quality)
	_sim.process_mode = PROCESS_MODE_PAUSABLE
	add_child(_sim)
	crossing.setup(self)
	add_child(crossing)
	prep.setup(self)
	add_child(prep)
	stock.setup(self)
	prep.vehicles = stock.keys
	add_child(stock)
	vehicle = Vehicles.find(Settings.values["vehicle"])
	var got := await _fetch([vehicle.scene, vehicle.visual], 0.0, 0.3, "Loading the " + str(vehicle.name).to_lower())
	if not got and vehicle.id != "car":
		vehicle = Vehicles.find("car")
		got = await _fetch([vehicle.scene, vehicle.visual], 0.0, 0.3, "Loading the car")
	if not got:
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
	_keep_models()
	await _warm_up()
	if Settings.values["prepare"] == "start":
		var show := func(share: float) -> void: screens.set_progress(share, "Preparing the garage")
		stock.progress.connect(show)
		await stock.fill(Settings.tier)
		stock.progress.disconnect(show)
		prep.plan(world, Settings.tier)
		await _finish_shaders(ShaderPrep.Rush.ALL, "Preparing everything")
		_mark("worlds")
	if _dev:
		_dev.car = car
	print("Loaded in %d ms, tier %d, %s" % [Time.get_ticks_msec() - t0, Settings.tier, RenderingServer.get_video_adapter_name()])
	to_menu()
	screens.notice(notice)
	_restock()

func _exit_tree() -> void:
	Stage.show_nothing(get_tree().root)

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

## Everything that is built once and then kept for every world and every vehicle.
func _make_rest() -> void:
	_sim.add_child(effects)
	_sim.add_child(ghost)
	_sim.add_child(_marker)
	_sim.add_child(_riders)
	_sim.add_child(traffic)
	traffic.set_tier(Settings.tier)
	_riders.set_quality(Settings.tier)
	_sim.add_child(input)
	_sim.add_child(camera)
	camera.make_current()
	add_child(audio)
	input.touch = touch
	hud.setup(timer)
	screens.build(Worlds.list(), Vehicles.list())

# --- vehicles --------------------------------------------------------------------------------------------

## Puts the vehicle of `entry` in place of the present one, if any, and tells everybody. Its files must be loaded.
func _put_vehicle(entry: Dictionary) -> void:
	vehicle = entry
	var old := car
	if old:
		_sim.remove_child(old)
	car = Vehicles.make(entry)
	_sim.add_child(car)
	visual = (load(entry.visual) as PackedScene).instantiate()
	visual.tier = Settings.tier
	car.add_child(visual)
	car.controls_locked = true
	water.set_wheels(car.wheels.size())
	effects.water = water
	effects.setup(car, entry.fx)
	camera.setup(car, visual, entry.camera)
	audio.setup(car, effects, entry.sound)
	audio.water = water
	input.car = car
	hud.set_car(car)
	ghost.set_model(Vehicles.model_files(entry, 0)[0], entry.ghost, float(visual.dims.get("length", 4.4)))
	if _dev:
		_dev.car = car
	car.connect("impact", func(strength: float, _at: Vector3) -> void:
		if strength > 0.7:
			camera.kick(clampf(strength / 9.0, 0.1, 0.9))
			if journey:
				journey.bump(strength))
	_can_fall = car.has_signal("fell")
	_down_t = 0.0
	if _can_fall:
		car.connect("fell", _on_fell)
	visual.set_paint(clampi(Settings.paint_of(entry.id), 0, visual.paint_names().size() - 1))
	_tell_screens()
	if old:
		old.queue_free()

func _tell_screens() -> void:
	var names: PackedStringArray = visual.paint_names()
	var colors: Array[Color] = []
	for i in names.size():
		colors.append(visual.paint_color(i))
	screens.set_vehicle(vehicle, names, colors)

## Held so that dropping a tier or entering the cockpit never reads from storage mid-drive.
func _keep_models() -> void:
	_kept.clear()
	for f in Vehicles.model_files(vehicle, Settings.tier):
		_kept.append(load(f))

## From the garage. Picks made while one is still loading are not lost: the last one counts.
func select_vehicle(id: String) -> void:
	if state != State.MENU:
		return
	_wanted = Vehicles.find(id).id
	if _swapping:
		return
	_swapping = true
	while _wanted != vehicle.id:
		var entry := Vehicles.find(_wanted)
		var quick := stock.ready_for(entry.id, Settings.tier)
		await screens.garage().cover(true, quick)
		var files: Array[String] = [entry.scene, entry.visual]
		files.append_array(Vehicles.model_files(entry, Settings.tier))
		if not await _fetch(files, 0.0, 1.0, ""):
			_wanted = vehicle.id
			screens.notice("The %s could not be loaded." % entry.name)
			_tell_screens()
			break
		# The new models first, so that nothing the two share is read twice; the old ones go with the last reference.
		var held: Array[Resource] = []
		for f in files:
			held.append(ResourceLoader.load_threaded_get(f))
		_put_vehicle(entry)
		_keep_models()
		held.clear()
		Settings.set_value("vehicle", entry.id)
		_apply_options()
		_move_car(world.spawn_transform())
		_suit_world()
		_load_best()
		if not quick:
			await _warm_vehicle()
	screens.garage().cover(false, stock.ready_for(vehicle.id, Settings.tier))
	_swapping = false

## Waits for a vehicle that is on its way. False when the player went somewhere else meanwhile.
func _settled() -> bool:
	if not _swapping:
		return true
	while _swapping:
		await get_tree().process_frame
	return state == State.MENU

## What a vehicle has to know about the world it stands in.
func _suit_world() -> void:
	_tint_t = 0.0
	_tint_to = CarDirt.color_of(str(Worlds.find(world_id).get("dust", "")))
	visual.set_dirt_color(_tint_to)
	if visual.has_method("set_destination_world"):
		visual.set_destination_world(world_id)
	_wash()
	visual.set_headlights(world.is_dark())
	visual.set_night(world.get("sun") != null and (world.time_names()[_time_i] as String) == "Night")
	visual.refresh_ground_light()

## Draws everything once behind the loading screen, so no shader compiles mid-corner.
func _warm_up() -> void:
	screens.set_progress(0.95, "Warming up")
	_mark("car+ui")
	camera.showroom = true
	effects.prewarm(car.global_position + Vector3.UP)
	_marker.put(car.global_position)
	await _warm_vehicle()
	_marker.hide()
	effects.clear()
	await _prepare_shaders()
	screens.set_progress(1.0, "Ready")
	_mark("warmup")

## The same for what belongs to the vehicle.
func _warm_vehicle() -> void:
	ghost.global_transform = car.global_transform
	ghost.visible = true
	visual.prewarm_flames(bool(vehicle.nitro))
	visual.auto_cockpit = false
	if visual.has_method("open_door"):
		visual.open_door(true, true)
	for i in 6:
		visual.set_cockpit_view(i < 3)
		await get_tree().process_frame
	visual.auto_cockpit = true
	if visual.has_method("open_door"):
		visual.open_door(false, true)
	ghost.visible = false
	visual.prewarm_flames(false)

# --- worlds ----------------------------------------------------------------------------------------------

## From the menu: swaps the world and comes back to the menu. Car, HUD and sound are kept.
func switch_world(id: String) -> void:
	if state != State.MENU:
		return
	if id == world_id:
		screens.open("menu")
		return
	if not await _settled():
		return
	_set_state(State.LOADING)
	screens.set_progress(0.0, "Loading")
	screens.loading_for(id)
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
	await crossing.settle()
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
	_end_journey()
	_end_race()
	_race_line = null
	_race_kept.clear()
	var old := world
	world = null
	_places.clear()
	_road = {}
	ghost.visible = false
	effects.clear()
	# Out of the physics space: there is nothing left to stand on.
	car.process_mode = PROCESS_MODE_DISABLED
	water.set_world(null)
	hud.set_world(PackedVector2Array())
	screens.world_map().set_world(null, null, Rect2(), PackedVector2Array())
	_map = {}
	_sim.remove_child(_stage)
	_stage.queue_free()
	_stage = null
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
	var room := Stage.new()
	_sim.add_child(room)
	room.add_child(w)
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
		_sim.remove_child(room)
		room.queue_free()
		await get_tree().process_frame
		return null
	held = null
	_stage = room
	return w

func _enter_world(w: Node3D, entry: Dictionary) -> void:
	world = w
	world_id = entry.id
	_is_open = world.has_method("is_open") and world.is_open()
	_stage.show_on(get_tree().root)
	if car == null:
		_make_rest()
		_put_vehicle(vehicle)
		_wire()
		_apply_options()
	water.set_world(world)
	car.process_mode = PROCESS_MODE_INHERIT
	car.controls_locked = true
	_move_car(world.spawn_transform())
	Settings.set_value("world", world_id)
	Atlas.learn(world_id, world)
	effects.set_ground(str(entry.get("dust", "")))
	var far: Variant = world.get("CAMERA_FAR")
	camera.far = float(far) if far != null else 12000.0
	timer.setup(world.track_length)
	_load_best()
	if _is_open:
		_map = Crossing.describe(world)
		_places = _map.places
		_show_hud_map()
	else:
		_places = []
		var loop: PackedVector2Array = world.minimap_points()
		loop.append(loop[0])
		var lines: Array[PackedVector2Array] = [loop]
		var box := Rect2(loop[0], Vector2.ONE)
		for p in loop:
			box = box.expand(p)
		_map = {"lines": lines, "places": _places, "spots": PackedVector2Array(), "box": box, "route": null,
			"far": RoadMap.build(lines, Screens.UI.TEXT, Screens.UI.INK)}
		hud.set_world(world.minimap_points())
	_show_menus(entry)
	var names: PackedStringArray = world.time_names()
	_set_time(clampi(Settings.time_of(world_id, Worlds.default_time(entry, names)), 0, names.size() - 1))

func _show_hud_map() -> void:
	hud.set_world(_map.loop, _map.near, _map.route)

func _show_menus(entry: Dictionary) -> void:
	screens.world_map().set_world(_map.far, _map.route, _map.box, _map.spots)
	screens.set_world(entry, world.time_names(), _is_open, _map.get("names", PackedStringArray()))

## The car drives into another world, which stands ready in its own room. change: from the old world's coordinates to the new one's.
## Everything that moves is carried over at once. What only menus show follows in the next frames.
func cross(room: Stage, w: Node3D, entry: Dictionary, map: Dictionary, time: int, change: Transform3D) -> void:
	var was_dark: bool = world.is_dark()
	_flush_chores()
	clear_point()
	if journey:
		journey.leave()
	_stage = room
	world = w
	world_id = entry.id
	_map = map
	_places = map.places
	room.eye.global_transform = change * camera.global_transform
	room.show_on(get_tree().root)
	car.carry(change)
	camera.carry(change)
	effects.carry(change)
	water.set_world(world)
	effects.set_ground(str(entry.get("dust", "")))
	_time_i = time
	_light_effects()
	_tint_from = _tint_to if _tint_t <= 0.0 else _tint()
	_tint_to = CarDirt.color_of(str(entry.get("dust", "")))
	_tint_t = TINT_TIME
	if world.is_dark() != was_dark:
		visual.set_headlights(world.is_dark())
	visual.set_night((world.time_names()[_time_i] as String) == "Night")
	if visual.has_method("set_destination_world"):
		visual.set_destination_world(world_id)
	_held_at = change * _held_at
	_facing = change.basis * _facing
	audio.set_place(world_id, world.is_dark(), world.spawn_transform().origin)
	_road = {}
	_road_tick = 0
	traffic.leave()
	_chores = [
		func() -> void:
			_show_hud_map()
			hud.message("Entering " + str(entry.name), 2.6),
		func() -> void: _show_menus(entry),
		func() -> void:
			timer.setup(world.track_length)
			_load_best(),
		func() -> void:
			Settings.set_time_of(world_id, _time_i)
			Settings.set_value("world", world_id),
		func() -> void: Atlas.learn(world_id, world)]
	_chores.append(func() -> void: _set_traffic(roam))
	if journey:
		_chores.insert(1, func() -> void: journey.enter(world, world_id, _map))
		_chores.insert(2, func() -> void: _riders.enter(world))
		_chores.append(_save_journey)

func _flush_chores() -> void:
	while not _chores.is_empty():
		(_chores.pop_front() as Callable).call()

func _tint() -> Color:
	return _tint_to.lerp(_tint_from, clampf(_tint_t / TINT_TIME, 0.0, 1.0))

func _wire() -> void:
	screens.start_requested.connect(start_drive)
	screens.resume_requested.connect(resume)
	screens.restart_requested.connect(_again)
	screens.journey_picked.connect(start_journey)
	screens.menu_requested.connect(to_menu)
	screens.finish_requested.connect(finish)
	screens.reset_requested.connect(func() -> void:
		resume()
		reset_to_road())
	screens.paint_changed.connect(func(i: int) -> void: visual.set_paint(i))
	screens.time_changed.connect(_set_time)
	screens.world_picked.connect(switch_world)
	screens.vehicle_picked.connect(select_vehicle)
	screens.travel_requested.connect(travel)
	screens.map_opened.connect(_show_on_map)
	screens.point_picked.connect(set_point)
	screens.point_cleared.connect(func() -> void:
		clear_point()
		_show_on_map(false))
	screens.atlas_opened.connect(_show_on_atlas)
	screens.depart_requested.connect(depart)
	screens.click.connect(func() -> void: audio.ui("ui_tick"))
	touch.shift_pressed.connect(input.shift)
	for src: Object in [touch, input]:
		src.connect("camera_pressed", _next_camera)
		src.connect("reset_pressed", reset_to_road)
		src.connect("look_back_changed", func(on: bool) -> void: camera.look_back = on)
	touch.pause_pressed.connect(pause)
	touch.map_pressed.connect(func() -> void: pause("map"))
	hud.map_moved.connect(func(r: Rect2) -> void: touch.map_rect = r)
	touch.map_rect = hud.map_rect()
	touch.look_moved.connect(camera.look_by)
	touch.look_held.connect(func(on: bool) -> void: camera.look_held = on)
	timer.lap_started.connect(func() -> void: ghost.begin())
	timer.lap_finished.connect(_on_lap)
	timer.sector_done.connect(func(_i: int, _t: float, _d: float) -> void:
		if trial:
			audio.ui("ui_ok"))
	quality.tier_changed.connect(_on_tier)
	Settings.changed.connect(func(k: String) -> void:
		_apply_options()
		if k == "traffic" and state == State.PAUSED:
			_set_traffic(roam))
	traffic.set_sounds(audio.loop("eng_1000_on"), audio.loop("bus_1000_on"), audio.rushes())

func _on_tier(t: int) -> void:
	if world:
		world.set_quality(t)
	visual.set_quality(t)
	effects.set_tier(t)
	_riders.set_quality(t)
	traffic.set_tier(t)
	if race:
		race.set_tier(t)
	if not _kept.is_empty(): # not while the first world still loads
		_keep_models()
		_prepare_shaders()
		prep.plan(world, t)
		_restock()

## The garage at the present graphics level, bit by bit in the menu. Nothing to do when that is there already.
func _restock() -> void:
	var before := Settings.tier
	await stock.fill(before)
	if state == State.MENU and before == Settings.tier:
		prep.plan(world, before)

func _prepare_shaders() -> void:
	var shaders := ShaderWarmup.new()
	_sim.add_child(shaders)
	await shaders.run(world, camera, Settings.tier)

func _set_time(i: int) -> void:
	_time_i = i
	world.set_time_of_day(i)
	_riders.suit()
	traffic.suit()
	_suit_world()
	_light_effects()
	audio.set_place(world_id, world.is_dark(), world.spawn_transform().origin)

func _light_effects() -> void:
	# TOD is a constant on the coast and may be a variable on an open world; get() reads both.
	var tod: Variant = world.get("TOD")
	if tod is Array and _time_i < (tod as Array).size():
		effects.set_light(tod[_time_i], world.sun.global_basis.z)

func _apply_options() -> void:
	car.auto_gears = Settings.values["auto_gears"]
	car.abs_on = Settings.values["abs"]
	car.tc_on = Settings.values["tc"]
	car.esc_on = Settings.values["esc"]
	camera.shake_on = Settings.values["camera_shake"]
	camera.view = clampi(Settings.values["camera"], 0, 5)
	if touch.mode != Settings.values["control"] or touch.manual == Settings.values["auto_gears"]:
		touch.layout()

func _set_state(s: State) -> void:
	_flush_chores()
	state = s
	# The engine evens out its time steps once it has learnt the screen's beat. The uneven frames of loading would teach it
	# a wrong one, and the first seconds on the road would move in uneven steps although every picture is on time.
	OS.delta_smoothing = s != State.LOADING
	get_tree().paused = s == State.PAUSED or s == State.RESULTS
	var on_road := s == State.COUNTDOWN or s == State.DRIVING
	hud.visible = on_road
	touch.visible = on_road and (force_touch or DisplayServer.is_touchscreen_available() or OS.has_feature("mobile"))
	hud.touch = touch.visible
	hud.layout()
	input.active = s == State.DRIVING
	quality.active = s == State.DRIVING
	if not input.active:
		input.clear()
	camera.showroom = s == State.MENU or s == State.LOADING
	camera.ui_shift = 0.27 if s == State.MENU else 0.0
	state_changed.emit(s)

func to_menu() -> void:
	crossing.cancel()
	_end_journey()
	_set_traffic(false)
	_end_race()
	audio.stop_engine()
	car.controls_locked = true
	ghost.visible = false
	hud.set_rival(Vector3.ZERO, false)
	effects.clear()
	_wash()
	_move_car(world.spawn_transform())
	screens.open("menu")
	_set_state(State.MENU)
	prep.plan(world, Settings.tier)

func start_drive(mode: String) -> void:
	if not await _settled():
		return
	if world == null or state == State.LOADING:
		return
	crossing.cancel()
	clear_point()
	var touring: bool = mode == "journey" and journey != null and _is_open
	if not touring:
		_end_journey()
	_end_race()
	var racing: bool = mode == "race" and Worlds.find(world_id).get("race") != null
	if racing and not await _ready_to_race():
		racing = false
	trial = mode == "trial" and vehicle.trial
	if _is_open and not trial and not racing and prep.left(ShaderPrep.Rush.NEAR) > 0:
		await _finish_shaders(ShaderPrep.Rush.NEAR, "Opening the roads")
	roam = _is_open and not trial and not racing
	_mode = "journey" if touring else "race" if racing else "trial" if trial else "free"
	screens.set_trial(trial, racing, touring)
	timer.restart()
	ghost.begin()
	ghost.visible = false
	effects.clear()
	_wash()
	if trial:
		_load_best() # laps driven for fun, with nitro, are not the time to beat
	var nitro: bool = vehicle.nitro and not trial
	car.nitro_enabled = nitro
	car.nitro_level = 1.0
	touch.set_nitro_on(nitro)
	hud.set_nitro_on(nitro)
	car.controls_locked = true
	if racing:
		_make_race()
	if touring:
		journey.enter(world, world_id, _map)
		_riders.enter(world)
	_move_car(race.grid_transform() if race else _journey_start() if touring else world.spawn_transform())
	_s = world.track_position(car.global_position).s
	_route_s = _s
	_forget_held()
	_set_traffic(roam)
	hud.set_timing(trial)
	hud.set_race(race)
	if touring:
		hud.set_journey(journey)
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

## Gets shaders of other worlds ready behind the loading screen: all of them at the start, or before driving off those behind the exits,
## when the player was quicker than the menu's preparations.
func _finish_shaders(what: ShaderPrep.Rush, text: String) -> void:
	var all := prep.left(what)
	if all == 0:
		return
	_set_state(State.LOADING)
	screens.set_progress(0.0, text)
	screens.loading_for(world_id)
	screens.open("loading")
	prep.rush = what
	while prep.left(what) > 0:
		var done := 1.0 - float(prep.left(what)) / all
		screens.set_progress(done, "%s  %d%%" % [text, roundi(done * 100.0)])
		await get_tree().process_frame
	prep.rush = ShaderPrep.Rush.NONE

## The rivals' files and the racing line, behind the loading screen the first time. False when something is missing.
func _ready_to_race() -> bool:
	if not _race_kept.is_empty() and _race_line:
		return true
	_set_state(State.LOADING)
	screens.set_progress(0.0, "Calling the rivals")
	screens.loading_for(world_id)
	screens.open("loading")
	await get_tree().process_frame
	await get_tree().process_frame
	var got := await _fetch(Race.FILES, 0.0, 0.8, "Calling the rivals")
	if got:
		for f in Race.FILES:
			_race_kept.append(ResourceLoader.load_threaded_get(f))
		_race_line = RaceLine.new()
		_race_line.build(world)
	return got

func _make_race() -> void:
	race = Race.new()
	_sim.add_child(race)
	race.setup(world, _race_line, car, visual, camera, effects, Worlds.find(world_id).race, vehicle.race, clampi(Settings.values["race_level"], 0, 2), Settings.tier, audio.rival_loop(Race.uses_formula_rivals(world, visual)))
	race.set_dirt_color(_tint_to)
	race.finished.connect(func() -> void:
		_over_t = ROLL_OUT
		audio.ui("go")
		hud.message("You won" if race.place == 1 else "Finished " + Screens.UI.place_text(race.place), ROLL_OUT, Screens.UI.ACCENT))
	_over_t = 0.0

func _end_race() -> void:
	if race == null:
		return
	hud.set_race(null)
	_sim.remove_child(race)
	race.queue_free()
	race = null

func _race_results() -> void:
	audio.stop_engine()
	var rows := race.results()
	var record: bool = Settings.set_race_best(world_id, vehicle.id, clampi(Settings.values["race_level"], 0, 2), race.place, race.me.time)
	screens.show_race(rows, record)
	_set_state(State.RESULTS)

func pause(page: String = "pause") -> void:
	if state == State.DRIVING or state == State.COUNTDOWN:
		_save_journey()
		_resume_to = state
		touch.release_all()
		screens.open(page)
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
		_move_car(world.respawn_transform(race.me.s if race else _route_s if _is_open else _s))
		_s = world.track_position(car.global_position).s
		_route_s = _s
		if race:
			race.player_moved(_s)
		timer.teleported(_s)
		_road_tick = 0
		camera.snap()
		_stuck = 0.0
		if trip:
			trip.moved()
	hud.message("Back on the road", 1.2)

## Every jump goes through here, so that an open world has the solid things around the new place ready in time.
func _move_car(t: Transform3D) -> void:
	if world.has_method("focus_at"):
		world.focus_at(t.origin)
	car.reset_to(t)
	water.clear()

func _put_car(t: Transform3D) -> void:
	_move_car(t)
	effects.clear()
	camera.snap()
	_stuck = 0.0
	_forget_held()
	if journey:
		journey.moved()
	if trip:
		trip.moved()

## Spotless again: a new drive, the menu or another world.
func _wash() -> void:
	dirt.clean()
	visual.set_dirt(0.0)

func _forget_held() -> void:
	_held_at = car.global_position
	_facing = -car.global_basis.z
	_tried_ahead = 0.0
	_tried_back = 0.0
	_road_tick = 0
	_road = {}

## Quick travel from the pause menu, Free Roam only: a jump would ruin a lap.
func travel(i: int) -> void:
	if not roam or journey or state != State.PAUSED or i < 0 or i >= _places.size():
		return
	_put_car(_places[i].transform)
	resume()
	hud.message(str(_places[i].name), 2.0)

func _show_on_map(whole: bool = true) -> void:
	var xf := car.global_transform
	screens.world_map().show_car(Transform2D(atan2(-xf.basis.z.x, xf.basis.z.z), Vector2(xf.origin.x, xf.origin.z)), trial or race != null, roam and journey == null, race.spots() if race else PackedVector2Array(), whole)
	var to: RefCounted = trip if trip else journey
	screens.world_map().show_goal(to.way if to else null, to.spot if to and to.spot_on else Vector2.INF)
	screens.set_point("%s, %s" % [trip.title, Hud._far(trip.distance)] if trip else "")

## A point to drive to, set on the map while paused. Any mode: the race, the lap or the journey goes on as before.
func set_point(at: Vector2) -> void:
	if state != State.PAUSED:
		return
	trip = Trip.new()
	trip.journey = journey
	trip.setup(world, _map.lines, _map.places, at, car.global_position, 1.0 if vehicle.id == "buggy" else 2.5)
	hud.set_journey(trip)
	_marker.put(trip.spot_3d)
	_show_on_map(false)

func clear_point() -> void:
	if trip == null:
		return
	trip = null
	hud.set_journey(journey)
	_marker.hide()
	_marker_seen = -1

func _trip_step(dt: float) -> void:
	trip.step(car.global_position, absf(car.speed), _road, dt)
	if trip.over:
		clear_point()
		hud.message("You are there", 2.6, Screens.UI.ACCENT)
		audio.ui("ui_ok")

func _show_on_atlas() -> void:
	screens.travel_map().show_at(world_id, str(vehicle.name), state == State.PAUSED, str(journey.goal().world) if journey else "")

## From the travel map: a free drive in that world. The world the player is already driving in just goes on.
func depart(id: String) -> void:
	if state == State.PAUSED:
		if id == world_id:
			resume()
			return
		to_menu()
	if state != State.MENU:
		return
	if id != world_id:
		await switch_world(id)
	if state == State.MENU and world_id == id:
		await start_drive("free")

# --- journeys --------------------------------------------------------------------------------------------

## From the menu, the pause or the results: goes on with a journey where it was left, or begins it. Fetches a vehicle and a world that suit.
func start_journey(id: String, afresh: bool = false) -> void:
	var d := Journeys.find(id)
	if d.is_empty() or _setting_off:
		return
	if state == State.PAUSED or state == State.RESULTS:
		to_menu()
	if state != State.MENU:
		return
	_setting_off = true
	if afresh:
		Settings.set_journey(id, {})
	if not vehicle.id in d.vehicles:
		await select_vehicle(d.vehicles[0])
		await _settled()
	var from := Journey.begin(d, Settings.journey(id))
	if state == State.MENU and from.world != world_id:
		await switch_world(from.world)
	_setting_off = false
	if state != State.MENU:
		return
	if world_id != from.world or not vehicle.id in d.vehicles or not _is_open:
		screens.open("menu")
		screens.notice("The journey could not be started.")
		return
	journey = Journey.new()
	journey.setup(d, Settings.journey(id))
	journey.reached.connect(func(text: String) -> void:
		hud.message(text, 3.2, Screens.UI.ACCENT)
		audio.ui("ui_ok")
		_save_journey())
	journey.doors.connect(func(open: bool) -> void:
		audio.door()
		if visual.has_method("open_door"):
			visual.open_door(open)
			visual.set_indicators(1 if open else 0))
	journey.finished.connect(func() -> void:
		_over_t = ROLL_OUT)
	if journey.def.kind == "bus":
		_riders.begin(journey, car)
	await start_drive("journey")

func _journey_start() -> Transform3D:
	var from := Journey.begin(journey.def, Settings.journey(journey.def.id))
	if from.has("pos") and not world.is_out_of_world(from.pos):
		return world.road_transform(from.pos, from.dir)
	return journey.last_stop(world, world_id)

func _save_journey() -> void:
	if journey and world and not journey.over:
		Settings.set_journey(journey.def.id, journey.save(car))

func _end_journey() -> void:
	clear_point()
	if journey == null:
		return
	_save_journey()
	journey = null
	_riders.end()
	_marker.hide()
	hud.set_journey(null)
	screens.world_map().show_goal(null, Vector2.INF)
	if visual.has_method("open_door"):
		visual.open_door(false, true)
		visual.set_indicators(0)

## True once it is over and its results are up.
func _journey_step(dt: float) -> bool:
	journey.step(car, _road, dt)
	if journey.changed != _marker_seen and trip == null:
		_marker_seen = journey.changed
		if journey.here and journey.spot_on:
			_marker.put(journey.spot_3d)
		else:
			_marker.hide()
	if not journey.over:
		return false
	_over_t -= dt
	if _over_t > 0.0:
		return false
	audio.stop_engine()
	var id: String = journey.def.id
	var record: bool = Settings.set_journey_best(id, journey.points, journey.time)
	Settings.set_journey(id, {})
	screens.show_journey(journey.def.name, journey.results(), record)
	_set_state(State.RESULTS)
	return true

## Restart button. A journey goes back to its last stop and keeps what was reached; from its results it begins again.
func _again() -> void:
	if journey == null:
		start_drive(_mode)
	elif journey.over:
		start_journey(journey.def.id, true)
	else:
		_put_car(journey.last_stop(world, world_id))
		resume()

func _next_camera() -> void:
	if state == State.DRIVING or state == State.COUNTDOWN:
		Settings.set_value("camera", camera.after(int(Settings.values["camera"])))
		camera.snap()
		hud.message(camera.names[camera.view], 1.0)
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
	if _stage and camera.is_inside_tree():
		_stage.eye.global_transform = camera.global_transform
	if car == null or state == State.LOADING:
		return
	if not _chores.is_empty():
		(_chores.pop_front() as Callable).call()
	camera.still = prep.busy()
	if state == State.MENU:
		visual.pose_showroom(-0.30, 0.4)
	else:
		visual.update_from(car, dt)
		visual.set_dirt(0.0 if Settings.values["keep_clean"] else dirt.value)
		if _tint_t > 0.0 and state != State.PAUSED:
			_tint_t -= dt
			visual.set_dirt_color(_tint())
	audio.inside = move_toward(audio.inside, 1.0 if camera.view == 3 and state != State.MENU else 0.0, dt * 4.0)
	camera.set_roughness(effects.roughness)
	camera.boost = car.nitro_active
	camera.fallen = _can_fall and car.fallen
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
		if race:
			race.go()

func _physics_process(dt: float) -> void:
	if state != State.DRIVING or get_tree().paused:
		return
	water.step(car, dt)
	if water.share > 0.0:
		dirt.rinse(water.washed(car, dt))
	else:
		dirt.step(car, dt)
	if water.too_deep:
		reset_to_road()
		hud.message("Too deep", 1.6)
		return
	if _can_fall and _get_up(dt):
		return
	if trip:
		_trip_step(dt)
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
	audio.echo = 1.0 - _open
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
	if race and _race_step(at, dt):
		return
	if trial and timer.running:
		ghost.record(timer.lap_time, car.global_transform)
	if timer.wrong_way and _down_t <= 0.0:
		hud.message("Wrong way", 0.4, Color("ff5245"))
	# Stranded: on its roof, below the world, or beached with the throttle open.
	var flipped: bool = car.global_basis.y.y < 0.35 and car.speed < 3.0
	var beached: bool = car.throttle > 0.5 and car.speed < 0.6 and off
	_stuck = _stuck + dt if flipped or beached else 0.0
	if _stuck > 2.2 or _lost(at):
		reset_to_road()

## True when the race has just put the car somewhere else or is over.
func _race_step(at: Dictionary, dt: float) -> bool:
	race.step(dt, at)
	if race.me.finished:
		_over_t -= dt
		if _over_t <= 0.0:
			_race_results()
			return true
	if race.cut:
		reset_to_road()
		hud.message("Shortcut: put back", 2.5, Screens.UI.ACCENT)
		return true
	# The way out of this world stays shut until the race is over.
	if _road_tick == 8 and absf(at.lateral) > 25.0 and world.has_method("exit_distance"):
		var i: int = world.nearest_exit(car.global_position)
		if i >= 0 and world.exit_distance(car.global_position) < float((world.exits() as Array[Dictionary])[i].dark):
			reset_to_road()
			hud.message("Tunnel closed while racing", 2.5, Screens.UI.ACCENT)
			return true
	return false

func _on_fell() -> void:
	_down_t = 0.0
	if state == State.DRIVING:
		hud.message("You came off", 1.6, Screens.UI.ACCENT)

## Back on the wheels by itself a moment after a fall. True when that has just happened.
func _get_up(dt: float) -> bool:
	if not car.fallen:
		_down_t = 0.0
		return false
	_stuck = 0.0
	_down_t += dt
	if _down_t < FALL_MIN or (car.speed > 1.0 and _down_t < FALL_MAX):
		return false
	reset_to_road()
	return true

func _set_traffic(on: bool) -> void:
	if on and Settings.values["traffic"]:
		traffic.enter(world, world_id, car, visual, camera)
	else:
		traffic.leave()

## Free Roam. Being off the road is normal here: only a car that really cannot go on is put back.
func _roam_step(dt: float) -> void:
	crossing.step(dt, _road)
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
	if journey and _journey_step(dt):
		return
	_open = move_toward(_open, 0.0 if world.in_tunnel(p) else 1.0, dt * 2.0)
	effects.set_open(_open)
	audio.echo = 1.0 - _open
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
	Settings.set_best_of(world_id, timer.best_time, vehicle.id)
	var f := FileAccess.open(Settings.lap_file(world_id, vehicle.id), FileAccess.WRITE)
	if f:
		f.store_var({"v": 1, "length": world.track_length, "time": timer.best_time, "splits": timer.best_splits, "trace": timer.best_trace, "ghost": ghost.playback})

func _load_best() -> void:
	timer.set_best(0.0, PackedFloat32Array([0, 0, 0]), PackedFloat32Array())
	ghost.playback = PackedFloat32Array()
	var f := FileAccess.open(Settings.lap_file(world_id, vehicle.id), FileAccess.READ)
	var d: Variant = f.get_var() if f else null
	if d is Dictionary and d.get("v") == 1 and absf(float(d.length) - world.track_length) < 1.0:
		timer.set_best(d.time, d.splits, d.trace)
		ghost.playback = d.ghost
	elif Settings.best_of(world_id, vehicle.id) > 0.0:
		Settings.set_best_of(world_id, 0.0, vehicle.id) # the circuit changed or the lap file is gone
