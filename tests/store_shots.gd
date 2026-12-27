extends SceneTree
## Store screenshots from the real game, driven by the debug autopilot.
## tools/heavy.sh godot --resolution 1920x1080 -s tests/store_shots.gd -- out=<dir> [only=1,2]
## name, world, where (metres along the route, or a place's name; unused in a race), time of day, paint, camera, seconds driven before the shot, vehicle, mode
const SHOTS := [
	["1_night_city", "city", "Old Town", 4, 0, 0, 3.5, "car", "free"], ["2_desert_race", "desert", 0.0, 1, 0, 0, 5.0, "car", "race"],
	["3_snow_mountains", "snow", "Village Square", 0, 0, 0, 3.0, "car", "free"], ["4_forest_bike", "forest", 1900.0, 0, 0, 0, 4.0, "bike", "free"],
	["5_hill_town_bus", "hills", "Hairpin Ghat", 0, 0, 1, 4.0, "bus", "free"], ["6_tropical_island", "island", "Palm Beach", 0, 1, 0, 4.0, "car", "free"],
	["7_desert_buggy", "desert", 300.0, 1, 0, 0, 4.0, "buggy", "free"], ["8_cockpit", "city", "Central Avenue", 4, 0, 3, 4.0, "car", "free"],
]
var out := "user://"
var only := PackedStringArray()

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): out = a.substr(4)
		elif a.begins_with("only="): only = a.substr(5).split(",")
	_run.call_deferred()

func _run() -> void:
	var st := root.get_node("Settings")
	st.use_profile("store")
	for k: Array in [["quality", 2], ["show_fps", false], ["seen_help", true], ["camera", 0], ["paint", 0], ["time", 0], ["master_vol", 0.0]]:
		st.set_value(k[0], k[1])
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.always_on_top = true # a covered window is not drawn, and the camera then lags the car
	root.add_child(main)
	current_scene = main
	var t0 := Time.get_ticks_msec()
	while main.state != 1:
		await process_frame
		if Time.get_ticks_msec() - t0 > 40000:
			print("FAIL: menu never opened")
			quit(1)
			return
	var dev: Node
	for c in main.get_children():
		if c.has_method("mark"): dev = c
	print("menu; helper ", dev)
	dev._auto = {"spots": 0}
	main.quality.active = false
	main.quality.set_process(false)
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_4X
	for q: Array in SHOTS:
		if not only.is_empty() and not only.has((q[0] as String).left(1)):
			continue
		if main.state != 1:
			main.to_menu()
		if main.world_id != q[1]:
			await main.switch_world(q[1])
		if main.vehicle.id != q[7]:
			await main.select_vehicle(q[7])
		await main.start_drive(q[8])
		t0 = Time.get_ticks_msec()
		while main.state != 3:
			await process_frame
			if Time.get_ticks_msec() - t0 > 20000:
				print("FAIL: stuck in state ", main.state)
				quit(1)
				return
		main._set_time(q[3])
		main.visual.set_paint(q[4])
		st.set_value("camera", q[5])
		var s: float = q[2] if q[2] is float else 0.0
		if q[2] is String:
			for pl in main.world.places():
				if pl.name == q[2]: s = main.world.track_position((pl.transform as Transform3D).origin).s
		var x: Transform3D = main.world.respawn_transform(s)
		if main.world.has_method("focus_at"):
			main.world.focus_at(x.origin)
		if q[8] != "race":
			main.car.reset_to(x)
			main._s = s
			main.camera.snap()
		# The autopilot steers along the route, which free roam does not track by itself.
		var until := Time.get_ticks_msec() + int(q[6] * 1000.0)
		while Time.get_ticks_msec() < until:
			await physics_frame
			main._s = main.world.track_position(main.car.global_position).s
		main.touch.set_process(false) # hold the pedal picture while its redraw is flushed
		main.touch._p_throttle.put(clampf(main.car.throttle, 0.0, 0.92))
		for i in 3:
			await process_frame
		await create_timer(0.001).timeout # timers fire after _process, so the camera has caught up with the car
		RenderingServer.force_draw()
		var im := root.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.save_png("%s/%s.png" % [out, q[0]])
		main.touch.set_process(true)
		print(q[0], " ", im.get_size(), " km/h ", int(main.car.speed * 3.6), " tris ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	quit()
