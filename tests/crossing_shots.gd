extends SceneTree
## Pictures of the last frames before and the first after a change of worlds, to compare by eye and by number.
## HEAVY_MAX=60 tools/heavy.sh godot --resolution 1600x720 --fixed-fps 60 -s res://tests/crossing_shots.gd -- quality=2 who=car view=0 out=/some/dir

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var a := {"quality": "2", "who": "car", "view": "0", "out": "/tmp", "from": "desert", "exit": "east", "kmh": "100", "time": "1"}
	for s in OS.get_cmdline_user_args():
		a[s.get_slice("=", 0)] = s.get_slice("=", 1)
	var st := root.get_node("Settings")
	st.use_profile("crossingtest")
	for k: Array in [["quality", int(a.quality)], ["world", a.from], ["world_loading", ""], ["vehicle", a.who], ["auto_gears", true], ["master_vol", 0.0], ["camera", int(a.view)], ["paint", 0]]:
		st.set_value(k[0], k[1])
	st.set_time_of(a.from, int(a.time))
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.add_child(main)
	current_scene = main
	while main.state != 1:
		await process_frame
	await main.start_drive("free")
	var x: Node = main.crossing
	var tun: float = main.world.Link.SWAP
	var e: Dictionary = main.world.exit_by_id(a.exit)
	var v := float(a.kmh) / 3.6
	var wheel := func() -> void:
		main.input.active = false
		var car: RigidBody3D = main.car
		var ex: Dictionary = main.world.exits()[main.world.nearest_exit(car.global_position)]
		var way := 1.0 if x.count == 0 else -1.0
		var s: float = tun - main.world.exit_distance(car.global_position)
		var l := car.global_transform.affine_inverse() * ((ex.portal as Transform3D) * (main.world.Link.at(s + way * (5.0 + v * 0.4)) as Transform3D) * Vector3(2.0 * way, 0, 0))
		car.steer = clampf(atan2(l.x, -l.z) * (1.0 if a.who == "bike" else 2.0), -1.0, 1.0)
		car.throttle = clampf((v - car.speed) * 0.5 + 0.15, 0.0, 1.0)
	var put := func(s: float) -> void:
		var at := (e.portal as Transform3D) * (main.world.Link.at(s) as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(2.0, 0.1, 0.0))
		main._put_car(at)
		main.car.linear_velocity = -at.basis.z * v
	physics_frame.connect(wheel)
	put.call(100.0)
	await create_timer(0.7).timeout
	put.call(130.0)
	while x.phase != 4:
		if tun - main.world.exit_distance(main.car.global_position) > 400.0:
			put.call(300.0)
		await process_frame
	put.call(tun - 150.0)
	var shots: Array[Image] = []
	var worlds := PackedStringArray()
	var extra := 0
	while extra < 3:
		await process_frame
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
		worlds.append(main.world_id)
		if a.has("trace"):
			var b: Node3D = main.car
			var eye: Vector3 = main.visual.cockpit_eye.global_position
			prints(x.count, "cam-eye", main.camera.global_position.distance_to(b.get_global_transform_interpolated() * b.to_local(eye)), "cam-body raw", b.to_local(main.camera.global_position), "cockpit", main.visual.cockpit_view)
		if x.count > 0:
			extra += 1
		elif shots.size() > 4:
			shots.pop_front()
			worlds.remove_at(0)
	var cam: Camera3D = main.camera
	var sp := cam.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(main.car.global_position + Vector3.UP, main.car.global_position + Vector3.UP + main.car.global_basis.x * -8.0)
	var h := sp.intersect_ray(q)
	print("camera in tunnel %s, wall to the left %.1f m away" % [main.world.in_tunnel(cam.global_position), q.from.distance_to(h.position) if h else INF])
	var tag := "%s/%s_q%s_v%s" % [a.out, a.who, a.quality, a.view]
	for i in shots.size():
		shots[i].convert(Image.FORMAT_RGB8)
		shots[i].save_png("%s_%d_%s.png" % [tag, i, worlds[i]])
		if i > 0:
			var m := shots[i].compute_image_metrics(shots[i - 1], false)
			print("%s frame %d (%s) against the one before (%s): mean difference %.2f of 255, brightness %.2f -> %.2f" % [tag.get_file(), i, worlds[i], worlds[i - 1], m.mean, _mean(shots[i - 1]), _mean(shots[i])])
	quit()

func _mean(im: Image) -> float:
	var t := im.duplicate() as Image
	t.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
	return t.get_pixel(0, 0).get_luminance() * 255.0
