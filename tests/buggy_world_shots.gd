extends SceneTree
## The buggy in the open worlds, alone or among five rivals (views pack, packr). HEAVY_MAX=290 tools/heavy.sh godot --resolution 1600x720 -s res://tests/buggy_world_shots.gd -- id=desert time=2 q=2,0 place=0 out=/dir [views=chase,driver,front,rear,pack [turn=degrees|sun]] [paint=0]
## turn=sun points the car at the sun. Prints draws and triangles of the buggy (with the pack, if shown).
var a := {"id": "desert", "q": "2", "time": "1", "place": "0", "out": "user://shots", "views": "chase,driver", "paint": "0", "turn": "0", "ahead": "0"}


func _initialize() -> void:
	for s: String in OS.get_cmdline_user_args():
		var kv := s.split("=")
		if kv.size() == 2: a[kv[0]] = kv[1]
	DirAccess.make_dir_recursive_absolute(a.out)
	_run()


func _frame() -> void:
	await process_frame
	RenderingServer.force_draw(false)


func _count() -> Vector2i:
	for i: int in 4: await _frame()
	var rs := RenderingServer
	return Vector2i(rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


func _run() -> void:
	var w := WorldRegistry.create(a.id) as OpenWorld
	if w == null:
		print("world could not be loaded")
		quit(1)
		return
	root.add_child(w)
	var tier := int((a.q as String).split(",")[0])
	w.set_quality(tier); w.set_time_of_day(int(a.time))
	var cam := Camera3D.new()
	cam.far = 12000.0; cam.near = 0.1; cam.fov = 60.0
	root.add_child(cam); cam.current = true
	await w.build()
	var buggy := (load("res://buggy/buggy_visual.tscn") as PackedScene).instantiate() as BuggyVisual
	root.add_child(buggy)
	if not buggy.is_node_ready(): await process_frame
	buggy.set_paint(int(a.paint))
	buggy.set_headlights(w.is_dark()); buggy.set_night(w.is_dark())
	var pack: Array[BuggyRival] = []
	for i: int in 5:
		var r := (load("res://buggy/buggy_rival.tscn") as PackedScene).instantiate() as BuggyRival
		root.add_child(r)
		pack.append(r)
		if not r.is_node_ready(): await process_frame
		r.set_look(i); r.set_headlights(w.is_dark()); r.visible = false
	var pl := w.places()
	print("places ", pl.map(func(p: Dictionary) -> String: return p.name))
	for ps: String in (a.place as String).split(","):
		var x: Transform3D = pl[int(ps)].transform
		if a.turn == "sun":
			var sun := w.find_children("*", "DirectionalLight3D", true, false)[0] as DirectionalLight3D
			var to_sun := sun.global_basis.z
			x.basis = Basis.looking_at(Vector3(to_sun.x, 0.0, to_sun.z).normalized())
		else: x.basis = x.basis.rotated(Vector3.UP, deg_to_rad(float(a.turn)))
		x.origin += x.basis * Vector3(0.0, 0.0, -float(a.ahead))
		x = _settle(x)
		buggy.global_transform = x
		for i: int in 5: pack[i].global_transform = _settle(x * Transform3D(Basis(Vector3.UP, 0.1 * (i - 2)), Vector3([-4.2, 3.4, -1.2, 5.6, -6.0][i], 0.0, [-7.0, -9.5, -16.0, -19.0, -24.0][i])))
		var views := {
			"chase": [x * Vector3(0, 2.7, 6.6), x * Vector3(0, 1.45, -2)],
			"front": [x * Vector3(-3.4, 1.5, -5.6), x * Vector3(0, 1.0, -0.2)], "rear": [x * Vector3(3.3, 1.9, 5.4), x * Vector3(0, 1.15, 0.2)],
			"pack": [x * Vector3(0, 2.7, 6.6), x * Vector3(0, 1.45, -2)]}
		for qs: String in (a.q as String).split(","):
			w.set_quality(int(qs)); buggy.set_quality(int(qs))
			root.scaling_3d_scale = [0.6, 0.8, 1.0][int(qs)]
			for vn: String in (a.views as String).split(","):
				for r: BuggyRival in pack:
					r.visible = vn == "pack"; r.set_quality(int(qs))
				buggy.set_cockpit_view(vn == "driver")
				if vn == "driver": cam.global_transform = buggy.cockpit_eye.global_transform
				else: cam.global_transform = Transform3D(Basis.looking_at((views[vn][1] - views[vn][0] as Vector3).normalized()), views[vn][0])
				buggy.refresh_ground_light()
				for i: int in 20: await _frame()
				buggy.pose_showroom(0.05, 0.6)
				buggy._wind = 0.7; buggy._wave = 2.0
				buggy._m_flag.set_shader_parameter(&"wind", 0.7)
				for r: BuggyRival in pack: if r.visible: r.pose(0.016, 26.0, 0.0, 1.0)
				buggy._m_display.set_shader_parameter(&"speed", 72.0)
				var with := await _count()
				var file := "%s/%s_p%s_t%s_q%s_%s.png" % [a.out, a.id, ps, a.time, qs, vn]
				root.get_texture().get_image().save_png(file)
				buggy.visible = false
				for r: BuggyRival in pack: r.visible = false
				var without := await _count()
				buggy.visible = true
				print("%s buggy draws %d tris %d" % [file.get_file(), with.x - without.x, with.y - without.y])
	quit()


## Stand on the ground: four rays, one per wheel.
func _settle(x: Transform3D) -> Transform3D:
	var space := root.world_3d.direct_space_state
	var p: Array[Vector3] = []
	for o: Vector3 in [Vector3(-0.92, 0, -1.4), Vector3(0.92, 0, -1.4), Vector3(-0.96, 0, 1.4), Vector3(0.96, 0, 1.4)]:
		var q := x * o
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(q + Vector3.UP * 30.0, q + Vector3.DOWN * 60.0))
		p.append(hit.position if hit.has("position") else q)
	var fwd := (p[0] + p[1] - p[2] - p[3]).normalized()
	var right := (p[1] + p[3] - p[0] - p[2]).normalized()
	return Transform3D(Basis.looking_at(fwd, right.cross(fwd)), (p[0] + p[1] + p[2] + p[3]) * 0.25)
