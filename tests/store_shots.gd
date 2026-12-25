extends SceneTree
## Store screenshots from the real game, driven by the debug autopilot.
## tools/heavy.sh godot --resolution 1920x1080 -s tests/store_shots.gd -- out=<dir> [only=1,2]
## name, metres along the lap, time of day, paint, camera, seconds driven before the shot
const SHOTS := [
	["1_coast_straight", 60.0, 0, 0, 0, 5.0], ["2_viaduct", 1830.0, 0, 3, 0, 4.0], ["3_hairpins", 3515.0, 0, 8, 0, 4.0], ["4_pine_forest", 3850.0, 0, 1, 0, 4.0],
	["5_tunnel", 4430.0, 0, 2, 0, 3.0], ["6_cockpit", 900.0, 0, 0, 3, 4.0], ["7_golden_hour", 6080.0, 1, 1, 0, 3.5], ["8_sunset", 1010.0, 2, 3, 0, 3.0],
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
	main.start_drive("free")
	while main.state != 3:
		await process_frame
		if Time.get_ticks_msec() - t0 > 60000:
			print("FAIL: stuck in state ", main.state, " paused ", paused)
			quit(1)
			return
	dev._auto = {"spots": 0}
	main.quality.active = false
	main.quality.set_process(false)
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_4X
	for q: Array in SHOTS:
		if not only.is_empty() and not only.has((q[0] as String).left(1)):
			continue
		main._set_time(q[2])
		main.visual.set_paint(q[3])
		st.set_value("camera", q[4])
		var x: Transform3D = main.world.respawn_transform(q[1])
		main.car.reset_to(x)
		main._s = q[1]
		main.camera.snap()
		await create_timer(q[5]).timeout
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
