extends SceneTree
## Screenshots + draw stats. tools/heavy.sh godot --resolution 1600x720 -s res://tests/world_shots.gd -- out=/dir tier=2 tod=0 views=drive:0,drive:900,...
## view kinds: drive:<s> (driver eye), chase:<s>, back:<s>, aerial, at:<x>/<y>/<z>/<yaw>/<pitch>, all
var out := "user://shots"
var tiers := [2]
var tods := [0]
var views: PackedStringArray = []
var use_car := false
var brk := false
var paint := 0
var sweep := 0.0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() < 2: continue
		match kv[0]:
			"out": out = kv[1]
			"tier": tiers = Array(kv[1].split(",")).map(func(x: String) -> int: return x.to_int())
			"tod": tods = Array(kv[1].split(",")).map(func(x: String) -> int: return x.to_int())
			"sweep": sweep = kv[1].to_float()
			"brk": brk = true
			"car": use_car = true; paint = kv[1].to_int()
			"views": views = kv[1].split(",")
	if views.is_empty() or views[0] == "all":
		views = ["drive:6990", "drive:420", "drive:980", "drive:1520", "drive:1790", "drive:2430", "chase:3010", "drive:3850", "drive:4540", "drive:5500", "chase:6150", "aerial"]
	DirAccess.make_dir_recursive_absolute(out)
	_run()

func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var w: World = load("res://world/world.tscn").instantiate()
	root.add_child(w)
	w.set_quality(tiers[0]); w.set_time_of_day(tods[0])
	var cam := Camera3D.new()
	cam.far = World.CAMERA_FAR; cam.near = 0.2; cam.fov = 60
	root.add_child(cam)
	cam.current = true
	var car: Node3D = null
	if use_car:
		car = (load("res://car/car_visual.tscn") as PackedScene).instantiate()
		root.add_child(car)
		car.set_paint(paint)
		print("paints ", car.paint_names())
	var t0 := Time.get_ticks_msec()
	await w.build()
	print("BUILD ms ", Time.get_ticks_msec() - t0)
	for i in 4: await _frame()
	for tier: int in tiers:
		w.set_quality(tier)
		if car: car.set_quality(tier)
		root.scaling_3d_scale = [0.6, 0.8, 1.0][tier]
		for tod: int in tods:
			w.set_time_of_day(tod)
			if sweep > 0.0: await _sweep(w, cam, car, tier, tod); continue
			for v in views:
				var a := v.split(":")
				var pos: Vector3; var fw: Vector3
				if a[0] == "aerial":
					pos = Vector3(-150, 620, 1250); fw = Vector3(0.12, -0.45, -1).normalized()
				elif a[0] == "at":
					var q := a[1].split("/"); pos = Vector3(q[0].to_float(), q[1].to_float(), q[2].to_float())
					fw = Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(q[4].to_float())).rotated(Vector3.UP, deg_to_rad(-q[3].to_float()))
				else:
					var s := a[1].to_float()
					var x := w.respawn_transform(s)
					var y := w.respawn_transform(s + 14.0)
					fw = (y.origin - x.origin).normalized()
					if a[0] == "back": fw = -fw
					pos = x.origin + Vector3.UP * (1.15 if a[0] != "chase" else 2.5) - x.basis.x * (0.35 if a[0] == "drive" else 0.0)
					fw = (fw + Vector3.DOWN * (0.02 if a[0] != "chase" else 0.10)).normalized()
				if car:
					car.visible = a[0] in ["chase", "car", "front"]
					var cs := a[1].to_float() if a.size() > 1 else 0.0
					car.global_transform = w.respawn_transform(cs + (6.0 if a[0] == "chase" else 0.0))
					var cb := car.global_transform
					if a[0] == "front":
						pos = cb * Vector3(-3.2, 1.25, -5.4); fw = (cb * Vector3(0, 0.6, 0) - pos).normalized()
					elif a[0] == "car":
						pos = cb * Vector3(0, 2.1, 6.2); fw = (cb * Vector3(0, 0.95, -2) - pos).normalized()
				cam.global_transform = Transform3D(Basis.looking_at(fw), pos)
				for i in 5: await _frame()
				var t1 := Time.get_ticks_usec()
				for i in 6: await _frame()
				var ms := (Time.get_ticks_usec() - t1) / 6000.0
				var rs := RenderingServer
				var vp := root.get_viewport_rid()
				var dv := rs.viewport_get_render_info(vp, rs.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, rs.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
				var tv := rs.viewport_get_render_info(vp, rs.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, rs.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
				var ds := rs.viewport_get_render_info(vp, rs.VIEWPORT_RENDER_INFO_TYPE_SHADOW, rs.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
				var ts := rs.viewport_get_render_info(vp, rs.VIEWPORT_RENDER_INFO_TYPE_SHADOW, rs.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
				var tot := rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
				var ttot := rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
				if brk: await _breakdown(w)
				print("t%d d%d %-12s draws %d+%d tris %dk+%dk  TOTAL %d draws %dk tris  %.1f ms" % [tier, tod, v, dv, ds, tv / 1000, ts / 1000, tot, ttot / 1000, ms])
				root.get_texture().get_image().save_png("%s/t%d_d%d_%s.png" % [out, tier, tod, v.replace(":", "_").replace("/", "_")])
	print("VRAM tex MB ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1e6, " buf MB ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1e6)
	quit()

func _breakdown(w: World) -> void:
	var g := {}
	for n in w.find_children("*", "GeometryInstance3D", true, false):
		if not n.visible: continue
		var k := "?"
		for m: String in w._mats: if w._mats[m] == n.material_override: k = m
		if not g.has(k): g[k] = []
		g[k].append(n)
	var rs := RenderingServer
	for k: String in g:
		var b := rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME); var bt := rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		w.set_process(false)
		for n: Node3D in g[k]: n.visible = false
		for i in 3: await _frame()
		print("    %-12s visible %3d  draws %3d  tris %dk" % [k, g[k].size(), b - rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), (bt - rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)) / 1000])
		for n: Node3D in g[k]: n.visible = true
		for i in 3: await _frame()
	w.set_process(true)

## Godot skips drawing while its window is covered; force it, or stats and images go stale.
func _frame() -> void:
	await process_frame
	RenderingServer.force_draw(false)

## Chase camera round the whole lap: worst draw calls and triangles including car and shadow pass.
func _sweep(w: World, cam: Camera3D, car: Node3D, tier: int, tod: int) -> void:
	var rs := RenderingServer
	var r: Array = []
	var s := 0.0
	while s < w.track_length:
		var cb := w.respawn_transform(s)
		if car: car.visible = true; car.global_transform = cb
		var pos := cb * Vector3(0, 2.1, 6.2)
		cam.global_transform = Transform3D(Basis.looking_at((cb * Vector3(0, 0.95, -2) - pos).normalized()), pos)
		for i in 3: await _frame()
		r.append([rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, int(s)])
		s += sweep
	r.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	print("SWEEP t%d d%d n=%d draws max %d p90 %d median %d  worst [draws, ktris, s] %s" % [tier, tod, r.size(), r[0][0], r[r.size() / 10][0], r[r.size() / 2][0], r.slice(0, 6)])
	var ws: float = r[0][2]
	r.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	print("SWEEP      ktris max %d p90 %d median %d  worst %s" % [r[0][1], r[r.size() / 10][1], r[r.size() / 2][1], r.slice(0, 4)])
	var cb := w.respawn_transform(ws); var pos := cb * Vector3(0, 2.1, 6.2)
	if car: car.global_transform = cb
	cam.global_transform = Transform3D(Basis.looking_at((cb * Vector3(0, 0.95, -2) - pos).normalized()), pos)
	for i in 5: await _frame()
	await _breakdown(w)
