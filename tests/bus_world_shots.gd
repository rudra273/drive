extends SceneTree
## The bus on real roads. HEAVY_MAX=290 tools/heavy.sh godot --resolution 1600x720 -s res://tests/bus_world_shots.gd -- id=country time=1 q=2,0 place=0 out=/dir [views=chase,driver,front,rear] [paint=0]
## Distances come from the garage entry, so the pictures show what the game shows. Prints draws and triangles of the bus alone.
const Registry := preload("res://vehicle/registry.gd")
var a := {"id": "country", "q": "2", "time": "1", "place": "0", "out": "user://shots", "views": "chase,driver", "paint": "0"}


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
	var bus := (load("res://bus/bus_visual.tscn") as PackedScene).instantiate() as BusVisual
	root.add_child(bus)
	if not bus.is_node_ready(): await bus.ready
	bus.set_paint(int(a.paint)); bus.set_destination_world(a.id)
	bus.set_headlights(w.is_dark()); bus.set_night(w.is_dark())
	var cfg: Dictionary = Registry.find("bus").camera
	var pl := w.places()
	print("places ", pl.map(func(p: Dictionary) -> String: return p.name))
	for ps: String in (a.place as String).split(","):
		var x: Transform3D = pl[int(ps)].transform
		bus.global_transform = x
		var views := {
			"chase": [x * Vector3(0, cfg.height[0], cfg.dist[0]), x * Vector3(0, cfg.anchor + 0.2, -2)],
			"front": [x * Vector3(-5.5, 1.7, -11.5), x * Vector3(0, 1.5, -1)], "rear": [x * Vector3(5.5, 2.6, 11.5), x * Vector3(0, 1.5, 1)]}
		for qs: String in (a.q as String).split(","):
			w.set_quality(int(qs)); bus.set_quality(int(qs))
			root.scaling_3d_scale = [0.6, 0.8, 1.0][int(qs)]
			for vn: String in (a.views as String).split(","):
				if vn == "driver": cam.global_transform = bus.cockpit_eye.global_transform
				else: cam.global_transform = Transform3D(Basis.looking_at((views[vn][1] - views[vn][0] as Vector3).normalized()), views[vn][0])
				bus.refresh_ground_light()
				for i: int in 20: await _frame()
				bus.pose_showroom(0.05, 0.6)
				bus._m_display.set_shader_parameter(&"speed", 72.0)
				var with := await _count()
				var file := "%s/%s_p%s_t%s_q%s_%s.png" % [a.out, a.id, ps, a.time, qs, vn]
				root.get_texture().get_image().save_png(file)
				bus.visible = false
				var without := await _count()
				bus.visible = true
				print("%s bus draws %d tris %d" % [file.get_file(), with.x - without.x, with.y - without.y])
	quit()
