extends SceneTree
## The motorcycle ridden on a real road in the real game: chase, first person, and a hard lean seen from outside.
## HEAVY_MAX=300 tools/heavy.sh godot --resolution 1600x720 -s tests/bike_visual_ride.gd -- out=<dir> [world=coast] [q=2] [time=1] [paint=0] [from=0] [secs=40] [vmax=34]
## Rides from `from` metres along the route, keeps the pictures taken at the greatest lean, and prints how far the drawn tyres are from the road.
var a := {"out": "user://", "world": "coast", "q": "2", "time": "1", "paint": "0", "from": "0", "secs": "40", "vmax": "34"}
var main: Node
var cam := Camera3D.new()
var bike: Bike
var visual: BikeVisual


func _initialize() -> void:
	for s: String in OS.get_cmdline_user_args():
		a[s.get_slice("=", 0)] = s.get_slice("=", 1)
	create_timer(280.0, true, false, true).timeout.connect(quit.bind(3))
	_run.call_deferred()


func _run() -> void:
	var st: Node = root.get_node("Settings")
	st.use_profile("bikeshots")
	for k: Array in [["vehicle", "bike"], ["quality", int(a.q)], ["vehicle_paint", {"bike": int(a.paint)}], ["world", a.world], ["world_loading", ""], ["auto_gears", true], ["master_vol", 0.0], ["camera", 0], ["keep_clean", true]]:
		st.set_value(k[0], k[1])
	st.set_time_of(a.world, int(a.time))
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	while main.state != 1:
		await process_frame
	main.quality.active = false
	main.quality.set_process(false)
	root.scaling_3d_scale = [0.6, 0.8, 1.0][int(a.q)]
	root.add_child(cam)
	cam.near = 0.1
	cam.far = main.camera.far
	bike = main.car
	visual = main.visual
	await create_timer(1.0).timeout
	await _save("menu")
	await main.start_drive("free")
	while main.state != 3:
		await process_frame
	main.hud.visible = false
	main.touch.visible = false
	var s: float = float(a.from)
	bike.reset_to(main.world.respawn_transform(s))
	bike.linear_velocity = -bike.global_basis.z * 20.0
	var best: float = 0.35
	var gaps: PackedFloat32Array = PackedFloat32Array()
	var fell: Array[bool] = [false]
	bike.fell.connect(func() -> void: fell[0] = true)
	var gap: float = 0.0
	var t: float = 0.0
	var straight: bool = false
	while t < float(a.secs):
		await process_frame
		t += root.get_process_delta_time()
		s = main.world.track_position(bike.global_position, s).s
		_ride(s)
		if t > 1.0 and bike.wheels[0].grounded and bike.wheels[1].grounded and not fell[0]:
			for i: int in 2:
				var d: float = _clearance(i)
				gap += d
				gaps.append(absf(d))
		if not straight and t > 3.0 and absf(bike.lean) < 0.05 and bike.speed > 24.0:
			straight = true
			await _views("road")
			for v: Array in [[3, "game_rider", false], [2, "game_hood", false], [0, "game_nitro", true]]:      # through the game's own cameras
				main.camera.view = v[0]
				main.camera.snap()
				if v[2]:
					Input.action_press("dr_nitro")
				for i: int in 25:
					await process_frame
					s = main.world.track_position(bike.global_position, s).s
					_ride(s)
				await _save(v[1])
			Input.action_release("dr_nitro")
		if absf(bike.lean) > best + 0.05 and not fell[0]:
			best = absf(bike.lean)
			await _views("lean")
	gaps.sort()
	print("RIDE lean %.0f deg, tyre to road: mean %.1f mm, 95 %% within %.1f mm, fell %s, draws in frame %d" % [rad_to_deg(best), gap / maxf(gaps.size(), 1) * 1000.0,
		(gaps[int(gaps.size() * 0.95)] if not gaps.is_empty() else 0.0) * 1000.0, fell[0], int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))])
	quit()


## Lowest point of the drawn tyre above the plane of the road it touches, m.
func _clearance(i: int) -> float:
	var w: WheelState = bike.wheels[i]
	var node: Node3D = visual.get_node("WheelF" if i == 0 else "WheelR")
	var at: Transform3D = bike.global_transform * visual.transform * node.transform
	var tube: float = 0.060 if i == 0 else 0.090
	var ring: float = (0.300 if i == 0 else 0.315) - tube
	var axle: Vector3 = at.basis.x.normalized()
	var down: Vector3 = (-w.normal - axle * (-w.normal).dot(axle)).normalized()
	return (at.origin + down * ring - w.normal * tube - w.contact).dot(w.normal)


func _ride(s: float) -> void:
	var v: float = bike.speed
	var aim: Vector3 = bike.global_transform.affine_inverse() * (main.world.respawn_transform(s + 7.0 + v * 0.55) as Transform3D).origin
	var flat: Vector2 = Vector2(aim.x * cos(bike.lean) , -aim.z)
	Input.action_press("dr_throttle", clampf((float(a.vmax) - v) * 0.4, 0.0, 1.0))
	bike.throttle = clampf((float(a.vmax) - v) * 0.4, 0.0, 1.0)
	var steer: float = clampf(atan2(flat.x, flat.y) * 3.4, -1.0, 1.0)
	Input.action_press("dr_right" if steer > 0.0 else "dr_left", absf(steer))
	Input.action_release("dr_left" if steer > 0.0 else "dr_right")


func _views(tag: String) -> void:
	paused = true
	await _shot(tag + "_chase", main.camera)
	var xf: Transform3D = bike.get_global_transform_interpolated()
	var f: Vector3 = Vector3(-xf.basis.z.x, 0.0, -xf.basis.z.z).normalized()
	var r: Vector3 = f.cross(Vector3.UP)
	var side: float = signf(bike.lean) if tag == "lean" else -1.0
	var mid: Vector3 = xf * Vector3(0.0, 0.72, 0.0)
	cam.fov = 36.0
	for p: Array in [["front", f * 3.4 + r * side * 1.7 + Vector3.UP * 0.25], ["rear", -f * 3.2 + r * side * 1.5 + Vector3.UP * 0.55]]:
		cam.look_at_from_position(mid + p[1], mid)
		cam.reset_physics_interpolation()
		await _shot(tag + "_" + p[0], cam)
	visual.auto_cockpit = false
	visual.set_cockpit_view(true)
	cam.fov = 58.0
	cam.near = 0.05
	cam.global_transform = xf * visual.cockpit_eye.transform
	await _shot(tag + "_rider", cam)
	cam.global_transform = xf * visual.hood_eye.transform
	await _shot(tag + "_hood", cam)
	cam.near = 0.1
	visual.set_cockpit_view(false)
	visual.auto_cockpit = true
	main.camera.make_current()
	paused = false


func _shot(tag: String, c: Camera3D) -> void:
	c.make_current()
	for i: int in 3:
		await process_frame
	await _save(tag)


func _save(tag: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/ride_%s_q%s_t%s_%s.png" % [a.out, a.world, a.q, a.time, tag])
