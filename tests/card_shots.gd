extends SceneTree
## Pictures for the menu cards, without any buttons.
const MODES := [["free", "forest", "Lake Jetty", 0, 0, "car", "free", 3.0], ["race", "circuit", "", 0, 0, "formula", "race", 3.4], ["trial", "desert", "Gorge Bridge", 0, 0, "buggy", "free", 4.0], ["journeys", "hills", "Hill Town", 0, 0, "bus", "free", 3.0], ["hill_line", "hills", "Hairpin Ghat", 0, 0, "bus", "free", 3.0]]
const RIDES := {"car": [5.4, 0.95, 0.55, 30.0], "buggy": [6.4, 1.3, 0.85, 30.0], "bike": [3.7, 1.0, 0.72, 30.0], "bus": [14.5, 2.6, 1.6, 30.0], "formula": [5.8, 0.92, 0.48, 30.0]}
var out := ""
func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): out = a.substr(4)
	_run.call_deferred()
func _snap(n: String) -> void:
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("%s/%s.png" % [out, n])
	print("SHOT ", n)
func _run() -> void:
	var st := root.get_node("Settings")
	st.use_profile("cardshots")
	for k: Array in [["quality", 2], ["show_fps", false], ["seen_help", true], ["welcomed", true], ["camera", 0], ["paint", 0], ["master_vol", 0.0], ["prepare", "menu"], ["vehicle", "car"], ["world", "country"], ["race_level", 1]]:
		st.set_value(k[0], k[1])
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.always_on_top = true
	root.add_child(main)
	current_scene = main
	while main.state != 1: await process_frame
	var dev: Node
	for c in main.get_children():
		if c.has_method("mark"): dev = c
	main.quality.active = false
	main.quality.set_process(false)
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_4X
	main._set_time(0)
	for id: String in RIDES:
		if main.vehicle.id != id: await main.select_vehicle(id)
		await create_timer(1.0).timeout
		main.screens.visible = false
		var r: Array = RIDES[id]
		var x: Transform3D = main.car.global_transform
		for w: Array in [["f", -1.0], ["r", 1.0]]:
			var eye := Camera3D.new()
			root.add_child(eye)
			eye.fov = r[3]
			eye.far = 6000.0
			var side: Vector3 = (x.basis.z * float(w[1]) * 0.80 + x.basis.x * 0.60).normalized()
			var p: Vector3 = x.origin + side * float(r[0]) * 1.45 + Vector3.UP * float(r[1])
			eye.global_transform = Transform3D(Basis.IDENTITY, p).looking_at(x.origin + Vector3.UP * float(r[2]))
			eye.make_current()
			await _snap("ride_%s_%s" % [id, w[0]])
			eye.queue_free()
		main.camera.make_current()
		main.screens.visible = true
	dev._auto = {"spots": 0}
	for q: Array in MODES:
		if main.state != 1: main.to_menu()
		if main.world_id != q[1]: await main.switch_world(q[1])
		if main.vehicle.id != q[5]: await main.select_vehicle(q[5])
		await main.start_drive(q[6])
		while main.state != 3: await process_frame
		main._set_time(q[3])
		main.visual.set_paint(q[4])
		if q[2] != "":
			var s := 0.0
			for pl in main.world.places():
				if pl.name == q[2]: s = main.world.track_position((pl.transform as Transform3D).origin).s
			main.car.reset_to(main.world.respawn_transform(s))
			main._s = s
			main.camera.snap()
		var until := Time.get_ticks_msec() + int(float(q[7]) * 1000.0)
		while Time.get_ticks_msec() < until:
			await physics_frame
			main._s = main.world.track_position(main.car.global_position).s
		for u: CanvasItem in [main.hud, main.touch, main.screens]: u.visible = false
		await _snap("mode_" + str(q[0]))
		for u: CanvasItem in [main.hud, main.touch, main.screens]: u.visible = true
	quit()
