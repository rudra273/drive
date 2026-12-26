extends SceneTree
## Pictures and draw statistics of an open world.
## tools/heavy.sh godot --resolution 1600x720 -s res://tests/open_world_shots.gd -- id=desert q=2 time=1 out=/dir [only=0,3,aerial] [at=x/z/yaw[/height[/pitch]]] [car=1] [brk=1]
## Views: every places() entry from chase-camera height, then `aerial`. only= picks by index or name part. q= and time= take lists. yaw 0 = north (-Z), 90 = east.
var a := {"id": "desert", "q": "2", "time": "", "only": "", "at": "", "out": "user://shots", "car": "1", "brk": "0"}

func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=")
		if kv.size() == 2: a[kv[0]] = kv[1]
	DirAccess.make_dir_recursive_absolute(a.out)
	_run()

func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var w := WorldRegistry.create(a.id) as OpenWorld
	if w == null: w = OpenWorld.new(); w.world_id = a.id # not in the menu (selftest)
	root.add_child(w)
	var tiers: Array = Array((a.q as String).split(",")).map(func(x: String) -> int: return x.to_int())
	var times: Array = Array((a.time as String).split(",")).map(func(x: String) -> int: return x.to_int()) if a.time != "" else [WorldRegistry.find(a.id).get("default_time", 0)]
	w.set_quality(tiers[0]); w.set_time_of_day(times[0])
	var cam := Camera3D.new()
	cam.far = 12000.0; cam.near = 0.2; cam.fov = 60
	root.add_child(cam); cam.current = true
	var t0 := Time.get_ticks_msec()
	await w.build()
	print("BUILD ms ", Time.get_ticks_msec() - t0)
	var car: Node3D = null
	if a.car == "1":
		car = (load("res://car/car_visual.tscn") as PackedScene).instantiate()
		root.add_child(car); car.set_paint(1)
	var views := []
	if a.at != "":
		for q: String in a.at.split(","):
			var f := q.split_floats("/")
			var pos := Vector3(f[0], 0, f[1]); pos.y = w.terrain_height(pos) + (f[3] if f.size() > 3 else 2.2)
			views.append(["at_" + q.replace("/", "_"), Transform3D(Basis(Vector3.UP, -deg_to_rad(f[2])) * Basis(Vector3.RIGHT, deg_to_rad(f[4] if f.size() > 4 else -4.0)), pos), null])
	else:
		var pl: Array[Dictionary] = w.places()
		var pick := (a.only as String).split(",", false)
		for i in pl.size():
			var ok := pick.is_empty()
			for q in pick: if q == str(i) or (not q.is_valid_int() and q.to_lower() in String(pl[i].name).to_lower()): ok = true
			if not ok: continue
			var x: Transform3D = pl[i].transform
			var pos := x * Vector3(0, 2.1, 6.2)
			views.append(["%d_%s" % [i, String(pl[i].name).to_snake_case()], Transform3D(Basis.looking_at((x * Vector3(0, 0.95, -2) - pos).normalized()), pos), x])
		if pick.is_empty() or "aerial" in pick: views.append(["aerial", Transform3D(Basis.looking_at(Vector3(0.25, -0.42, -1).normalized()), Vector3(-250, 520, 1250)), null])
	for i in 4: await _frame()
	for q: int in tiers:
		w.set_quality(q)
		if car: car.set_quality(q)
		root.scaling_3d_scale = [0.6, 0.8, 1.0][q]
		for t: int in times:
			w.set_time_of_day(t)
			if car: car.set_headlights(w.is_dark())
			for v: Array in views:
				if car: car.visible = v[2] != null
				if car and v[2] != null: car.global_transform = v[2]
				cam.global_transform = v[1]
				for i in 14: await _frame()
				var rs := RenderingServer
				print("q%d t%d %-28s draws %3d  tris %4dk" % [q, t, v[0], rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
				if a.brk == "1": await _breakdown(w)
				root.get_texture().get_image().save_png("%s/%s_q%d_t%d_%s.png" % [a.out, a.id, q, t, v[0]])
	print("VRAM tex MB ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1e6, " buf MB ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1e6)
	quit()

func _frame() -> void:
	await process_frame
	RenderingServer.force_draw(false)

func _breakdown(w: Node3D) -> void:
	var g := {}
	for n: GeometryInstance3D in w.find_children("*", "GeometryInstance3D", true, false):
		if not n.visible: continue
		var k := "own"
		for m: String in w._mats: if w._mats[m] == n.material_override: k = m
		if not g.has(k): g[k] = []
		g[k].append(n)
	var rs := RenderingServer
	w.set_process(false)
	for k: String in g:
		var b := rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME); var bt := rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		for n: Node3D in g[k]: n.visible = false
		for i in 3: await _frame()
		print("    %-16s nodes %3d  draws %3d  tris %dk" % [k, g[k].size(), b - rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), (bt - rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)) / 1000])
		for n: Node3D in g[k]: n.visible = true
		for i in 3: await _frame()
	w.set_process(true)
