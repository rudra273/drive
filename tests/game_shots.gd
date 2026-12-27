extends SceneTree
## Screenshots. godot --resolution 1600x720 -s tests/game_shots.gd -- out=/dir shots=menu,settings,hud,trial,pause,results,cockpit,hood,far,smoke
## Real input path: held keys drive the car. Uses its own settings profile.

var out := "user://"
var shots := PackedStringArray(["menu", "settings", "hud"])
var main: Node
var opts := {}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("shots="):
			shots = a.substr(6).split(",")
		elif "=" in a:
			opts[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_run.call_deferred()

func _run() -> void:
	var st := root.get_node("Settings")
	st.use_profile("shots")
	st.set_value("best_lap", 0.0)
	for k: String in ["paint", "time", "quality"]:
		st.set_value(k, int(opts.get(k, 2 if k == "quality" else 0)))
	st.set_value("control", opts.get("control", "wheel"))
	st.set_value("steer_side", opts.get("side", "right"))
	st.set_value("auto_gears", opts.get("manual", "0") == "0")
	st.set_value("show_fps", true)
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.add_child(main)
	current_scene = main
	if "loading" in shots:
		await _frames(8)
		await _save("loading")
	while main.state != 1:
		await process_frame
	await _wait(1.5)
	for s in shots:
		match s:
			"loading": pass
			"menu":
				await _save("menu")
				main.camera._shot_t = 99.0
				await _wait(0.6)
				await _save("menu2")
			"controls", "settings", "display", "sound", "credits", "privacy":
				main.screens.open("settings")
				main.screens.show_tab({"controls": "Controls", "settings": "Driving", "display": "Display", "sound": "Sound", "credits": "Credits", "privacy": "Privacy"}[s])
				await _frames(4)
				await _save(s)
				main.screens.go_back()
			"welcome":
				main.screens.open("welcome")
				await _frames(4)
				await _save(s)
				main.screens.open("menu")
			"count":
				await main.start_drive("trial")
				await _wait(1.8)
				await _save(s)
			_:
				await _drive(s)
	quit()

func _drive(s: String) -> void:
	await main.start_drive("trial" if s in ["trial", "results"] else "free")
	root.get_node("Settings").set_value("camera", {"cockpit": 3, "hood": 2, "far": 1}.get(s, 0))
	while main.state != 3:
		await process_frame
	if s == "trial":
		main.timer.best_time = 91.234
		main.timer.best_splits = PackedFloat32Array([30, 31, 30.234])
		var tr := PackedFloat32Array()
		for i in 900:
			tr.append(i * 0.24)
		main.timer.best_trace = tr
	if s == "results":
		main.timer.best_time = 88.402
		var laps: Array[Dictionary] = [
			{"time": 95.31, "valid": true, "splits": PackedFloat32Array([31.2, 33.1, 31.01]), "best": true, "diff": 0.0},
			{"time": 90.2, "valid": false, "splits": PackedFloat32Array([30.2, 30.0, 30.0]), "best": false, "diff": -5.11},
			{"time": 88.402, "valid": true, "splits": PackedFloat32Array([29.9, 30.1, 28.402]), "best": true, "diff": -6.9}]
		main.timer.laps = laps
		main.finish()
		await _frames(6)
		await _save(s)
		main.to_menu()
		return
	var c: Vector2 = main.touch.point_of("throttle") + Vector2(0, 40)
	_touch(1, c, true)
	var t0 := Time.get_ticks_msec()
	var limit := float(opts.get("t", 6.0))
	while Time.get_ticks_msec() - t0 < limit * 1000.0:
		_autosteer()
		await process_frame
	if s == "ghost":
		for i in 40:
			main.ghost.record(i * 0.1, main.world.respawn_transform(main._s + 9.0).translated(Vector3.ZERO))
		main.ghost.keep_recording()
		main.ghost.show_at(1.0, Vector3(0, 90, 0))
		main.ghost.set_process(false)
		main.set_process(false)
		await _frames(3)
		await _save(s)
		main.set_process(true)
		main.to_menu()
		return
	if s == "smoke" and not opts.has("grass"):
		_touch(2, main.touch.point_of("handbrake"), true)
		main.car.linear_velocity = main.car.linear_velocity.rotated(Vector3.UP, 0.5)
		main.car.esc_on = false
		await _wait(0.9)
	await _save(s)
	if opts.has("grass"):
		main.car.global_position += main.car.global_basis.x * -9.0 + Vector3.UP * 0.6
		await _wait(0.9)
		await _save("dust")
	if opts.has("nohud"):
		main.hud.visible = false
		await _save(s + "_nohud")
		main.touch.modulate.a = 0.0
		main.touch.hide()
		await _save(s + "_noui")
	_touch(2, Vector2.ZERO, false)
	_touch(1, c, false)
	if s == "pause":
		main.pause()
		await _frames(4)
		await _save(s)
	main.to_menu()
	await _wait(0.3)

func _autosteer() -> void:
	var car: RigidBody3D = main.car
	var ahead: Transform3D = main.world.respawn_transform(fposmod(main._s + 9.0 + car.speed * 0.55, main.world.track_length))
	var l := car.global_transform.affine_inverse() * ahead.origin
	main.touch._wheel_angle = clampf(atan2(l.x, -l.z) * 2.6, -1.6, 1.6)
	main.touch._fingers[7] = {"role": 1, "pos": main.touch.point_of("wheel")}
	if car.speed > float(opts.get("v", 24)):
		main.car.throttle = 0.3

func _touch(id: int, p: Vector2, on: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.position = root.get_final_transform() * p
	e.pressed = on
	Input.parse_input_event(e)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _wait(t: float) -> void:
	await create_timer(t, true).timeout

func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var f := "%s/%s_%dx%d.png" % [out, n, img.get_width(), img.get_height()]
	img.save_png(f)
	print(f, "  cpu ms ", snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01), " phys ", snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01), "  fps ", Engine.get_frames_per_second(), "  draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "  tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
