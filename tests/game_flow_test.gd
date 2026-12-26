extends SceneTree
## Whole-game flow, headless: godot --headless -s tests/game_flow_test.gd   (exit code 1 on failure)
## Touches go through Input.parse_input_event, the same path real fingers take.

const LapTimer := preload("res://game/lap_timer.gd")
const Worlds := preload("res://game/worlds.gd")
const Stub := preload("res://tests/stub_open_world.gd")
const STUB := "res://tests/stub_open_world.gd"
var fails := 0
var main: Node
var st: Node

func _initialize() -> void:
	_run.call_deferred()

func ok(cond: bool, what: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + what)
	if not cond:
		fails += 1

func _run() -> void:
	st = root.get_node("Settings")
	var real_before := FileAccess.get_md5("user://settings.cfg") if FileAccess.file_exists("user://settings.cfg") else ""
	for f: String in ["settings_flowtest.cfg", "best_lap_flowtest.dat", "best_lap_stub_a_flowtest.dat", "best_lap_stub_b_flowtest.dat"]:
		if FileAccess.file_exists("user://" + f):
			DirAccess.remove_absolute("user://" + f)
	st.use_profile("flowtest")
	Worlds.extra = [{"id": "stub_a", "name": "Stub A", "blurb": "Grid", "scene": STUB, "default_time": "Night"}, {"id": "stub_b", "name": "Stub B", "blurb": "Grid", "scene": STUB},
		{"id": "gone", "name": "Gone", "blurb": "", "scene": "res://worlds/gone/none.tscn"}]
	_lap_logic()
	_quality_logic()
	await _boot()
	ok(main.state == 1, "boots to the menu")
	ok(main.trial == false and main.screens.page == "menu", "menu page shown")
	ok(main.car.controls_locked, "car held in the showroom")
	st.set_value("paint", 2)
	main.screens._mode_btns["trial"].pressed.emit()
	ok(st.get_value("mode") == "trial", "mode picker stores the choice")
	main.screens._start.pressed.emit()
	ok(main.state == 2, "Drive starts the countdown")
	await _wait(1.0)
	ok(main.car.speed < 0.3, "car stands still during the countdown")
	await _until(func() -> bool: return main.state == 3, 6.0)
	ok(main.state == 3 and not main.car.controls_locked, "lights out: driving")

	# --- touch: throttle and wheel with two fingers
	var t: Control = main.touch
	ok(t.visible, "touch controls visible")
	_touch(0, t.point_of("throttle") + Vector2(0, 30), true)
	await _wait(1.6)
	ok(main.car.throttle > 0.95, "full throttle from one finger (%.2f)" % main.car.throttle)
	ok(main.car.speed > 5.0, "car pulls away (%.1f m/s)" % main.car.speed)
	var c: Vector2 = t.point_of("wheel_centre")
	var r: Vector2 = t.point_of("wheel") - c
	_touch(1, c + r, true)
	for i in 10:
		_drag(1, c + r.rotated(deg_to_rad(6.0 * (i + 1))))
		await process_frame
	await _ticks(4)
	ok(t.steer > 0.2 and main.car.steer > 0.2, "wheel turned right by a second finger (%.2f)" % main.car.steer)
	ok(main.car.throttle > 0.95, "throttle still held while steering")
	_touch(1, c, false)
	await _wait(0.7)
	ok(absf(t.steer) < 0.02, "wheel centres itself on release")
	_drag(0, t.point_of("throttle_base") - Vector2(0, 60))
	await _ticks(4)
	ok(main.car.throttle > 0.15 and main.car.throttle < 0.75, "part throttle low on the pedal (%.2f)" % main.car.throttle)
	_drag(0, t.point_of("brake") + Vector2(0, 20))
	await _ticks(4)
	ok(main.car.brake > 0.9 and main.car.throttle < 0.05, "sliding across changes to the brake")
	_touch(2, t.point_of("handbrake"), true)
	await _ticks(4)
	ok(main.car.handbrake > 0.9 and main.car.brake > 0.9, "handbrake with a third finger")
	_touch(2, Vector2.ZERO, false)
	_touch(0, Vector2.ZERO, false)
	await _ticks(4)
	ok(main.car.brake == 0.0 and main.car.handbrake == 0.0, "all released")

	# --- camera, buttons mode
	_touch(3, t.point_of("camera"), true)
	await process_frame
	_touch(3, t.point_of("camera"), false)
	await _ticks(2)
	ok(st.get_value("camera") == 1, "camera button changes view")
	st.set_value("control", "buttons")
	_touch(0, t.point_of("left"), true)
	await _wait(0.4)
	ok(main.car.steer < -0.5, "left button steers left")
	_touch(0, Vector2.ZERO, false)
	st.set_value("control", "wheel")

	# --- keyboard
	_key(KEY_W, true)
	await _wait(0.5)
	ok(main.car.throttle > 0.95, "W is throttle")
	_key(KEY_W, false)

	# --- pause / back
	_touch(0, t.point_of("throttle") + Vector2(0, 30), true)
	await _ticks(2)
	_touch(1, t.point_of("pause"), true)
	await process_frame
	await process_frame
	ok(main.state == 4 and paused, "pause button pauses")
	ok(main.car.throttle == 0.0, "inputs cleared on pause")
	var p0: Vector3 = main.car.global_position
	await _wait(0.4)
	ok(main.car.global_position.is_equal_approx(p0), "car frozen while paused")
	_touch(0, Vector2.ZERO, false)
	_touch(1, Vector2.ZERO, false)
	main.screens.open("settings")
	main.go_back()
	ok(main.screens.page == "pause" and main.state == 4, "back leaves settings to pause")
	main.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	ok(main.state == 3 and not paused, "Android back resumes")
	main.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	ok(main.state == 4, "losing the app pauses")
	main.resume()

	# --- reset
	main.car.global_position += Vector3(0, 3, 0) + main.car.global_basis.x * 14.0
	await _ticks(3)
	main.reset_to_road()
	await _wait(0.6)
	var at: Dictionary = main.world.track_position(main.car.global_position)
	ok(absf(at.lateral) < at.width * 0.5, "reset puts the car on the road")
	ok(not main.timer.running or not main.timer.valid, "a reset lap does not count")

	# --- a simulated lap through the live timer: saved with ghost, restored after a restart
	var L: float = main.world.track_length
	main.set_physics_process(false)
	main.timer.restart()
	_run_laps(main.timer, main.ghost, main.world, L, 60.0)
	ok(absf(main.timer.best_time - L / 60.0) < 0.02, "lap time right (%.3f, want %.3f)" % [main.timer.best_time, L / 60.0])
	ok(absf(st.get_value("best_lap") - main.timer.best_time) < 0.001, "best lap saved")
	main.finish()
	ok(main.state == 5 and main.screens.page == "results", "results shown")
	var best: float = main.timer.best_time
	main.queue_free()
	await process_frame
	await process_frame
	paused = false
	st.use_profile("flowtest")
	ok(st.get_value("paint") == 2 and st.get_value("mode") == "trial", "settings survive a restart")
	await _boot()
	ok(absf(main.timer.best_time - best) < 0.001 and main.ghost.playback.size() > 80, "best lap and ghost restored")
	main.ghost.show_at(best * 0.5, Vector3(0, 500, 0))
	ok(main.ghost.visible, "ghost plays back")
	main.start_drive("trial")
	await _wait(0.5)
	ok(main.audio.voices() <= 10, "at most 10 voices (%d)" % main.audio.voices())
	await _worlds(best)
	var real_after := FileAccess.get_md5("user://settings.cfg") if FileAccess.file_exists("user://settings.cfg") else ""
	ok(real_before == real_after, "real settings untouched")
	main.queue_free()
	await process_frame
	print("%s: %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)

## Picking, switching, free roam, travel, records and fallback, on the stub worlds.
func _worlds(coast_best: float) -> void:
	print("Worlds")
	ok(not Worlds.list().any(func(e: Dictionary) -> bool: return e.id == "gone"), "a world that is not installed is not offered")
	ok(Worlds.find("coast").id == "coast", "the coast is always there")
	main.to_menu()
	main.screens._world_btn.pressed.emit()
	ok(main.screens.page == "worlds" and main.screens._cards.size() == Worlds.list().size(), "picker opens with %d worlds" % main.screens._cards.size())
	main.go_back()
	ok(main.screens.page == "menu" and main.state == 1, "back closes the picker")
	var car: Node = main.car
	var links := _links()
	var coast: WeakRef = weakref(main.world)
	main.screens._world_btn.pressed.emit()
	await _pick("stub_a")
	ok(main.state == 1 and main.world_id == "stub_a" and st.get_value("world") == "stub_a", "picking a world opens and stores it")
	ok(coast.get_ref() == null, "the old world is gone")
	ok(main.car == car, "same car")
	ok(main.world._tod == 1 and st.time_of("coast", 9) == 0, "first visit uses the world's default time")
	main.screens._time_paint.call()
	st.set_time_of("stub_a", 0)
	main._set_time(0)
	ok(main.screens._mode_btns["free"].text == "Free Roam", "menu says Free Roam")

	# back and forth: count what is left behind once everything has been loaded once
	await _pick("coast")
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	Node.print_orphan_nodes()
	var nodes: Array[int] = []
	var mem: Array[float] = []
	for i in 3:
		await _pick("stub_a")
		ok(main.world._tod == 0, "round %d: chosen time remembered" % (i + 1))
		await _pick("coast")
		await _wait(0.3)
		nodes.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		mem.append(OS.get_static_memory_usage() / 1048576.0)
	print("  nodes %s, memory MB %s" % [nodes, mem])
	ok(nodes[0] == nodes[2], "no nodes left behind (%d, %d)" % [nodes[0], nodes[2]])
	var lost := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	if lost > orphans:
		Node.print_orphan_nodes()
	ok(lost <= orphans, "no new orphan nodes (%d, was %d)" % [lost, orphans])
	ok(absf(mem[2] - mem[0]) < 2.0, "memory steady (%.1f MB)" % (mem[2] - mem[0]))
	ok(_links() == links, "no signal connected twice (%d)" % links)
	ok(main.world_id == "coast" and absf(main.timer.best_time - coast_best) < 0.001, "coast record still there")

	# free roam
	await _pick("stub_a")
	ok(main.timer.best_time == 0.0 and main.ghost.playback.is_empty(), "a new world starts without a record")
	main.start_drive("free")
	ok(main.state == 3 and not main.car.controls_locked, "Free Roam starts at once")
	ok(main.hud._frame.visible and not main.hud._map.visible, "open-world map in the HUD")
	_key(KEY_W, true)
	await _wait(1.2)
	ok(main.car.speed > 3.0, "drives off (%.1f m/s)" % main.car.speed)
	_key(KEY_W, false)
	ok(not main.timer.running, "no clock")
	main.car.reset_to(Transform3D(Basis(Vector3.UP, 0.3), Vector3(70, 0.1, 90)))
	await _wait(3.0)
	ok(main.car.global_position.distance_to(Vector3(70, 0, 90)) < 3.0, "parked off the road: left alone")
	_key(KEY_W, true)
	await _wait(1.0)
	_key(KEY_W, false)
	ok(main.car.global_position.x < 72.0 and main.car.speed > 1.0, "drives across open land")
	main.reset_to_road()
	await _wait(0.4)
	var road: Dictionary = main.world.nearest_road(main.car.global_position)
	ok(road.dist < 5.0, "reset goes to the closest road (%.1f m)" % road.dist)
	ok((-main.car.global_basis.z).dot(Vector3.FORWARD) > 0.95, "and keeps the car's direction")
	main.car.reset_to(Transform3D(Basis(Vector3.BACK, PI), Vector3(60, 1.2, 60)))
	await _wait(3.4)
	ok(main.car.global_basis.y.y > 0.9 and main.world.nearest_road(main.car.global_position).dist < 5.0, "a flipped car is put back")
	main.car.reset_to(Transform3D(Basis.IDENTITY, Vector3(60, -20, 60)))
	await _wait(0.3)
	ok(main.car.global_position.y > -1.0, "a car below the ground is put back")
	main._forget_held()
	main.car.freeze = true
	main.input.active = false
	main.car.set_physics_process(false)
	var spot: Vector3 = main.car.global_position
	main.car.gear = 1
	main.car.throttle = 1.0
	await _wait(3.0)
	ok(main._tried_ahead > 2.0 and main.car.global_position.distance_to(spot) < 0.1, "blocked ahead only: left to reverse out")
	main.car.gear = -1
	main.car.throttle = 0.0
	main.car.brake = 1.0
	await _wait(1.8)
	ok(main._tried_ahead == 0.0 and main._tried_back < 1.0, "blocked both ways: put back")
	main.car.freeze = false
	main.car.set_physics_process(true)
	main.input.active = true

	# places
	main.pause()
	ok(main.screens._map_btn.visible, "pause offers the map")
	main.screens.open("map")
	ok(main.screens._place_grid.get_child_count() == 4, "map lists the places")
	(main.screens._place_grid.get_child(2) as Button).pressed.emit()
	await _wait(0.4)
	ok(main.state == 3 and main.car.global_position.distance_to(main.world.places()[2].transform.origin) < 2.0, "quick travel to a place")

	# time trial and records of its own
	main.start_drive("trial")
	ok(main.state == 2 and main.hud._route.visible, "Time Trial has the countdown and shows the route")
	main.pause()
	main.screens.open("map")
	var before: Vector3 = main.car.global_position
	main.travel(1)
	ok(main.car.global_position.is_equal_approx(before) and not main.screens._place_grid.visible, "no quick travel in a Time Trial")
	main.go_back()
	main.resume()
	main.set_physics_process(false)
	main.timer.restart()
	_run_laps(main.timer, main.ghost, main.world, main.world.track_length, 50.0)
	main.set_physics_process(true)
	var own: float = main.timer.best_time
	ok(absf(own - main.world.track_length / 50.0) < 0.02 and absf(st.best_of("stub_a") - own) < 0.001, "record saved for this world")
	ok(absf(st.get_value("best_lap") - coast_best) < 0.001, "coast record untouched")
	main.to_menu()
	await _pick("stub_b")
	ok(main.timer.best_time == 0.0, "the other world has none")
	await _pick("stub_a")
	ok(absf(main.timer.best_time - own) < 0.001 and main.ghost.playback.size() > 80, "record and ghost come back")

	# fallback
	await _pick("coast")
	print("  (errors about stub_b not building are expected)")
	Stub.broken = true
	await _pick("stub_b")
	Stub.broken = false
	ok(main.state == 1 and main.world_id == "coast" and st.get_value("world") == "coast", "a world that fails falls back to the coast")
	ok(main.screens._notice.visible and "Stub B" in main.screens._notice.text, "with a message: " + main.screens._notice.text)
	ok(st.get_value("world_loading") == "", "nothing marked as loading")
	st.set_value("world", "stub_a")
	st.set_value("world_loading", "stub_a")
	main.queue_free()
	await process_frame
	await process_frame
	await _boot()
	ok(main.world_id == "coast" and main.screens._notice.visible, "after dying while loading a world: starts on the coast")
	var real := Worlds.list().filter(func(e: Dictionary) -> bool: return not e.id in ["coast", "stub_a", "stub_b"])
	for e: Dictionary in real:
		await _real(e)

## A finished world from worlds/, checked against the same contract.
func _real(e: Dictionary) -> void:
	print("Real world: " + e.id)
	await _pick(e.id)
	ok(main.world_id == e.id, "opens")
	if main.world_id != e.id:
		return
	main.start_drive("free")
	await _wait(1.0)
	ok(main.car.wheels.any(func(w: RefCounted) -> bool: return w.grounded), "stands on the ground")
	_key(KEY_W, true)
	await _wait(1.5)
	_key(KEY_W, false)
	ok(main.car.speed > 3.0, "drives")
	for i in main._places.size():
		main.pause()
		main.travel(i)
		await _wait(0.6)
		var want: Vector3 = main._places[i].transform.origin
		ok(main.car.global_position.distance_to(want) < 2.5 and main.car.global_basis.y.y > 0.8, "place: %s (%.1f m off)" % [main._places[i].name, main.car.global_position.distance_to(want)])
	main.car.reset_to(main.car.global_transform.translated(main.car.global_basis.x * 25.0 + Vector3.UP * 3.0))
	main.reset_to_road()
	await _wait(0.6)
	ok(main.world.nearest_road(main.car.global_position).dist < 8.0, "reset to the closest road")
	main.to_menu()
	var nodes: Array[int] = []
	var mem: Array[float] = []
	for i in 3:
		await _pick("coast")
		await _wait(0.3)
		nodes.append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		mem.append(OS.get_static_memory_usage() / 1048576.0)
		await _pick(e.id)
		ok(main.world_id == e.id and main.world.terrain_height(main.car.global_position) < main.car.global_position.y + 1.0, "opens again (%d)" % (i + 1))
	print("  nodes %s, memory MB %s" % [nodes, mem])
	ok(nodes[0] == nodes[2] and absf(mem[2] - mem[0]) < 3.0, "nothing left behind (%d nodes, %.2f MB)" % [nodes[2] - nodes[0], mem[2] - mem[0]])
	await _pick("coast")

func _pick(id: String) -> void:
	main.screens.world_picked.emit(id)
	await process_frame
	await _until(func() -> bool: return main.state == 1, 60.0)

## All connections of the objects that outlive a world.
func _links() -> int:
	var n := 0
	for o: Object in [main.car, main.timer, main.screens, main.hud, main.touch, main.input, main.quality, st, main.effects, main.audio]:
		for s: Dictionary in o.get_signal_list():
			n += o.get_signal_connection_list(s.name).size()
	return n

func _boot() -> void:
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.add_child(main)
	current_scene = main
	await _until(func() -> bool: return main.state == 1, 60.0)

func _run_laps(timer: RefCounted, ghost: Node3D, world: Node3D, L: float, v: float) -> void:
	timer.go(L - 20.0)
	var s := L - 20.0
	var dt := 1.0 / 120.0
	var guard := 0
	while timer.laps.is_empty() and guard < 200000:
		guard += 1
		s = fposmod(s + v * dt, L)
		timer.step(s, v, false, dt)
		if guard % 12 == 0 and timer.running:
			ghost.record(timer.lap_time, world.respawn_transform(s))

func _lap_logic() -> void:
	print("Lap logic")
	var t := LapTimer.new()
	t.setup(1000.0)
	var dt := 1.0 / 120.0
	var drive := func(from: float, to: float, v: float) -> void:
		var s := from
		while s < to:
			s += v * dt
			t.step(fposmod(s, 1000.0), v, false, dt)
	t.go(980.0)
	ok(not t.running, "waits for the line when starting behind it")
	drive.call(980.0, 2010.0, 50.0)
	ok(t.laps.size() == 1 and absf(t.laps[0].time - 20.0) < 0.01, "interpolated lap time %.3f" % (t.laps[0].time if t.laps.size() else -1.0))
	ok(t.laps[0].valid and t.laps[0].best, "first clean lap is best")
	ok(absf(t.laps[0].splits[0] - 6.667) < 0.02 and absf(t.laps[0].splits[0] + t.laps[0].splits[1] + t.laps[0].splits[2] - t.laps[0].time) < 0.001, "sectors add up")
	drive.call(2010.0, 2500.0, 40.0)
	ok(t.has_delta and absf(t.delta - 2.45) < 0.1, "live delta %.2f" % t.delta)
	t.step(501.0, 40.0, true, dt)
	ok(not t.valid, "leaving the track invalidates")
	drive.call(2501.0, 3005.0, 90.0)
	ok(t.laps.size() == 2 and not t.laps[1].valid and absf(t.best_time - 20.0) < 0.01, "invalid lap never becomes best")
	drive.call(3005.0, 3100.0, 50.0)
	t.step(600.0, 50.0, false, dt)
	ok(not t.valid, "a jump along the track is a cut")
	var s := 600.0
	for i in 200:
		s -= 20.0 * dt
		t.step(s, 20.0, false, dt)
	ok(t.wrong_way, "wrong way detected")
	for i in 60:
		s += 20.0 * dt
		t.step(s, 20.0, false, dt)
	ok(not t.wrong_way, "wrong way clears")
	t.restart()
	t.go(5.0)
	for i in 100:
		t.step(fposmod(5.0 - i * 0.2, 1000.0), 24.0, false, dt)
	ok(not t.running, "reversing over the line stops the lap")
	for i in 100:
		t.step(fposmod(-15.0 + i * 0.3, 1000.0), 36.0, false, dt)
	ok(t.laps.is_empty() and t.running and t.valid, "rolling back and forth over the line gives no lap")

func _quality_logic() -> void:
	print("Quality logic")
	var Q: GDScript = load("res://game/quality.gd")
	var gb := 1073741824
	ok(Q.guess("Adreno (TM) 750", 11 * gb, 8, true) == 2, "Galaxy S24 Ultra: high")
	ok(Q.guess("Mali-G52 MC2", 4 * gb, 8, true) == 0, "Mali-G52, 4 GB: low")
	ok(Q.guess("Adreno (TM) 642L", 6 * gb, 8, true) == 1, "Adreno 642L, 6 GB: medium")
	ok(Q.guess("Mali-G68 MC4", 8 * gb, 8, true) == 1, "Mali-G68: medium")
	var q: Node = Q.new()
	root.add_child(q)
	st.set_value("auto_tier", 2)
	q.start()
	for i in 40:
		q.evaluate(24.0, 0.75)
	ok(st.tier == 0 or st.tier == 1, "overload lowers scale, then tier (%d)" % st.tier)
	var low: float = q.share()
	for i in 200:
		q.evaluate(16.7, 0.75)
	ok(q.share() > low and q.share() >= 0.99, "scale recovers when there is headroom")
	var flips := 0
	var last: float = q.share()
	for i in 200:
		q.evaluate(20.0 if q.share() > 0.85 else 16.7, 0.75)
		if q.share() != last:
			flips += 1
		last = q.share()
	ok(flips < 24, "hysteresis: %d changes in 150 s at the edge" % flips)
	q.queue_free()
	st.set_value("auto_tier", 1)

func _touch(id: int, p: Vector2, on: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.position = root.get_final_transform() * p
	e.pressed = on
	Input.parse_input_event(e)

func _drag(id: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = id
	e.position = root.get_final_transform() * p
	Input.parse_input_event(e)

func _key(k: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame
	await process_frame

func _wait(t: float) -> void:
	await create_timer(t, true).timeout

func _until(cond: Callable, limit: float) -> void:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < limit * 1000.0:
		await process_frame
