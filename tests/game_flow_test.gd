extends SceneTree
## Whole-game flow, headless: godot --headless -s tests/game_flow_test.gd   (exit code 1 on failure)
## Touches go through Input.parse_input_event, the same path real fingers take.

const LapTimer := preload("res://game/lap_timer.gd")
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
	for f: String in ["settings_flowtest.cfg", "best_lap_flowtest.dat"]:
		if FileAccess.file_exists("user://" + f):
			DirAccess.remove_absolute("user://" + f)
	st.use_profile("flowtest")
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
	var real_after := FileAccess.get_md5("user://settings.cfg") if FileAccess.file_exists("user://settings.cfg") else ""
	ok(real_before == real_after, "real settings untouched")
	main.queue_free()
	await process_frame
	print("%s: %d failed" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)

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
