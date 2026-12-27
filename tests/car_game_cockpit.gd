extends SceneTree
## Cockpit inside the real game. godot --resolution 1600x720 -s tests/car_game_cockpit.gd -- <existing out dir> <quality 0-2> <time 0-3>[,<time>...] [sweep]

func _initialize() -> void:
	var a: PackedStringArray = OS.get_cmdline_user_args()
	if a.size() < 3 or not DirAccess.dir_exists_absolute(a[0]):
		printerr("usage: -- <existing out dir> <quality 0-2> <time 0-3>[,...] [sweep]")
		quit(1)
		return
	_run.call_deferred(a)


func _run(a: PackedStringArray) -> void:
	var st: Node = root.get_node("Settings")
	st.use_profile("car_shots")
	st.set_value("quality", int(a[1]))
	st.set_value("paint", 0)
	st.set_value("time", int(a[2].get_slice(",", 0)))
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	while main.state != 1:
		await process_frame
	await main.start_drive("free")
	st.set_value("camera", 3)
	while main.state != 3:
		await process_frame
	main.hud.visible = false
	for t: String in a[2].split(","):
		main.call("_set_time", int(t))
		await create_timer(0.8).timeout
		await _launch(main, 33.0)
		_dump(main.visual)
		await _save("%s/game_q%s_t%s.png" % [a[0], a[1], t])
	if a.size() > 3:
		await _sweep(main, a[0])
	quit()


func _dump(v: CarVisual) -> void:
	var gl: Variant = v._m_cockpit.get_shader_parameter(&"ground_light")
	print("ground_light=", gl, " cabin_light=", v._m_cockpit.get_shader_parameter(&"cabin_light"), " key=", v._light_key, " cockpit_view=", v.cockpit_view, " tier=", v.tier)
	for p: StringName in [&"speed", &"rev", &"red", &"gear"]:
		print("  display ", p, "=", v._m_display.get_shader_parameter(p))
	for c: Node in v.get_children():
		var m: MeshInstance3D = c as MeshInstance3D
		if m != null and m.visible and m.mesh != null:
			var s: String = ""
			for i: int in m.mesh.get_surface_count():
				var o: ShaderMaterial = m.get_surface_override_material(i) as ShaderMaterial
				s += " " + (o.shader.resource_path.get_file() if o != null else "none")
			print("  ", m.name, s)


## At speed the camera and the car move between the two reads, so the auto switch must not depend on speed.
func _sweep(main: Node, dir: String) -> void:
	var v: CarVisual = main.visual
	for ms: float in [0.0, 10.0, 20.0, 35.0, 60.0]:
		await _launch(main, ms)
		var on: int = 0
		var flips: int = 0
		var far: float = 0.0
		var was: bool = v.cockpit_view
		for i: int in 40:
			await process_frame          # emitted before _process: what CarVisual is about to see
			far = maxf(far, main.camera.global_position.distance_to(v.cockpit_eye.global_position))
			on += int(v.cockpit_view)
			flips += int(v.cockpit_view != was)
			was = v.cockpit_view
		print("%5.1f m/s: last-frame eye-camera gap max %.3f m, cockpit shown %d/40 frames, %d switches" % [main.car.speed, far, on, flips])
	await _save(dir + "/sweep_end.png")


func _launch(main: Node, ms: float) -> void:
	main.car.reset_to(main.world.spawn_transform())
	await create_timer(0.3).timeout
	main.car.linear_velocity = -main.car.global_basis.z * ms
	await create_timer(0.25).timeout


func _save(p: String) -> void:
	for i: int in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(p)
