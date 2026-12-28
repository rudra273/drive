extends SceneTree
## Pictures and draw statistics of an open world.
## tools/heavy.sh godot --resolution 1600x720 -s res://tests/open_world_shots.gd -- id=desert q=2 time=1 out=/dir [only=0,3,aerial] [at=x/z/yaw[/height[/pitch]]] [car=1] [brk=1]
## fix=1: the fixed comparison views in FIXED (on the road, in the lane, chase camera), for before and after pictures.
## exit=-60,-15,40,250,530,40r: on the drive out of the first exit, metres from the tunnel mouth, r = coming back in.
## info=/file.json: try other values of the world's info (tod, dust, shaders ...), kinds or covers without baking.
## Views: every places() entry from chase-camera height, then `aerial`. only= picks by index or name part. q= and time= take lists. yaw 0 = north (-Z), 90 = east.
var a := {"id": "desert", "q": "2", "time": "", "only": "", "at": "", "out": "user://shots", "car": "1", "brk": "0", "fix": "0", "tm": "", "exit": "", "info": "", "look": "chase", "bench": "0"} ## look=front,side,near: the car itself, with fix=1
## name, x, z, heading (degrees, 0 = north, 90 = east), optional "off" = stand on the ground there, not on the road
const FIXED := {"forest": [["start", -1012.0, 250.0, 1.0], ["west_bend", -986.0, -563.0, 31.0], ["north", 2.0, -975.0, 80.0], ["east", 936.0, -548.0, 136.0], ["lake_side", 933.0, 541.0, 213.0], ["south", -68.0, 922.0, 284.0]],
	"desert": [
	["reel", 455.0, 42.0, 72.0], ["straight_east", -150.0, 693.0, 87.0], ["straight_west", 180.0, 668.0, 267.0], ["canyon_north", 445.0, 190.0, 5.0],
	["canyon_mid", 405.0, -60.0, 350.0], ["canyon_south", 355.0, -270.0, 160.0], ["arch", 690.0, 640.0, 95.0], ["lake", -960.0, -640.0, 75.0, "off"], ["rim_west", 60.0, -1140.0, 262.0], ["dirt", -80.0, 1090.0, 105.0]]}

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
	var held: Resource = null
	if a.info != "": # the engine gets the same cached resource
		held = load("res://worlds/%s/world.res" % a.id); var o: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a.info))
		for k: String in o:
			if k == "tod": for t: String in o.tod: held.d.info.tod[t] = o.tod[t]
			elif k in ["kinds", "covers"]: # {"oak": {"ranges": [...]}}
				for q: Dictionary in held.d[k]: if o[k].has(q.name): q.merge(o[k][q.name], true)
			else: held.d.info[k] = o[k]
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
	if a.fix == "1":
		var names := (a.only as String).split(",", false)
		for q: Array in FIXED.get(a.id, []):
			if not names.is_empty() and not q[0] in names: continue
			var yaw := deg_to_rad(q[3]); var fw := Vector3(sin(yaw), 0, -cos(yaw)); var at := Vector3(q[1], 0, q[2]); at.y = w.terrain_height(at)
			var x := w.road_transform(at, fw) if q.size() < 5 else Transform3D(Basis.looking_at(fw), at + Vector3.UP * 0.05)
			var pos := x * Vector3(0, 2.1, 6.2)
			if a.look != "chase":
				for l: String in (a.look as String).split(","):
					var from: Vector3 = {"front": Vector3(-1.7, 1.45, -4.9), "side": Vector3(-5.2, 1.2, -1.6), "near": Vector3(2.2, 1.7, 4.4)}[l]
					views.append([q[0] + "_" + l, Transform3D(Basis.looking_at((x * Vector3(0, 0.62, 0) - x * from).normalized()), x * from), x])
				continue
			views.append([q[0], Transform3D(Basis.looking_at((x * Vector3(0, 1.25, -2) - pos).normalized()), pos), x])
	elif a.exit != "": # chase camera behind the car, metres from the mouth of the first exit; r = driving back in
		var e := w.exits()[0]; var pts: PackedVector3Array = w._d.edges[e.edge].p
		for q: String in a.exit.split(","):
			var s := q.trim_suffix("r").to_float(); var x: Transform3D
			if s >= 0.0: x = (e.portal as Transform3D) * w.Link.at(s)
			else: # the road points are 2 m apart
				var i := maxi(pts.size() - 1 + int(s / 2.0), 1); x = Transform3D(Basis.looking_at(pts[mini(i + 1, pts.size() - 1)] - pts[i - 1]), pts[i])
			if q.ends_with("r"): x.basis = x.basis.rotated(Vector3.UP, PI)
			x = x.translated_local(Vector3(2, 0.03, 0)); var pos := x * Vector3(0, 2.1, 6.2)
			views.append(["exit_" + q, Transform3D(Basis.looking_at((x * Vector3(0, 1.25, -2) - pos).normalized()), pos), x])
	elif a.at != "":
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
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	if a.tm != "": w.env.tonemap_mode = (a.tm as String).to_int() as Environment.ToneMapper ## 2 filmic, 3 ACES, 4 AgX
	for i in 4: await _frame()
	for q: int in tiers:
		w.set_quality(q)
		if car: car.set_quality(mini(q, 2))
		root.scaling_3d_scale = [0.6, 0.8, 1.0, 1.34][q]
		for t: int in times:
			w.set_time_of_day(t)
			if car: car.set_headlights(w.is_dark())
			for v: Array in views:
				if car: car.visible = v[2] != null
				if car and v[2] != null: car.global_transform = v[2]
				cam.global_transform = v[1]
				for i in 14: await _frame()
				var rs := RenderingServer
				var gpu := 0.0
				for i in 30: await _frame(); gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()) / 30.0
				print("q%d t%d %-28s gpu %5.2f ms  draws %3d  tris %4dk" % [q, t, v[0], gpu, rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), rs.get_rendering_info(rs.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
				if a.bench == "1": # frame time with the graphics chip as the limit: bigger picture, 4x multisampling. Middle of 5 rounds
					root.msaa_3d = Viewport.MSAA_4X; root.scaling_3d_scale = 2.0
					for i in 20: await _frame()
					var ms: Array[float] = []
					for r in 5:
						var b0 := Time.get_ticks_usec()
						for i in 20: RenderingServer.force_draw(true)
						ms.append((Time.get_ticks_usec() - b0) / 20000.0)
					ms.sort(); print("BENCH %-28s %5.2f ms  (%.2f to %.2f)" % [v[0], ms[2], ms[0], ms[4]])
					continue
				if a.brk == "1": await _breakdown(w)
				root.get_texture().get_image().save_png("%s/%s_q%d_t%d_%s.png" % [a.out, a.id, q, t, v[0]])
	print("VRAM tex MB ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1e6, " buf MB ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1e6)
	quit()

func _frame() -> void:
	await process_frame
	RenderingServer.force_draw(false)

func _breakdown(w: Node3D) -> void:
	var g := {}
	var kind := {}
	for l: Dictionary in w._layers: for n: Node in l.nodes: kind[n] = "%s_%d" % [w._d.kinds[l.k].name, l.l]
	for n: GeometryInstance3D in w.find_children("*", "GeometryInstance3D", true, false):
		if not n.visible: continue
		var k: String = kind.get(n, "own")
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
