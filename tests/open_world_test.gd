extends SceneTree
## Checks one open world: roads, junctions, ground, resets, places, real car, budgets.
## Physics: HEAVY_MAX=120 tools/heavy.sh godot --headless --fixed-fps 120 -s res://tests/open_world_test.gd -- id=desert
## Budgets: HEAVY_MAX=120 tools/heavy.sh godot --resolution 1600x720 -s res://tests/open_world_test.gd -- id=desert parts=budget
## tod=<0-4> measures budgets at another time of day; sunlight (0) costs more than overcast.
## args: id=, parts=geo,drive,budget (default geo,drive; budget needs a window), turns=<junction runs of the real car, default 12>
const LIMIT := [[120, 90], [250, 140], [450, 200]] ## k triangles, draws per tier
var a := {"id": "desert", "parts": "geo,drive", "turns": "12", "v": "0", "tod": ""} ## v=1 lists every bad sample
var w: OpenWorld
var fails := 0
var space: PhysicsDirectSpaceState3D
var ray := PhysicsRayQueryParameters3D.new()
var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.split("=")
		if kv.size() == 2: a[kv[0]] = kv[1]
	rng.seed = 11
	_run()

func check(ok: bool, what: String, info := "") -> void:
	if not ok: fails += 1
	print("%s %s%s" % ["ok   " if ok else "FAIL ", what, "" if info == "" else "  (" + info + ")"])

func _run() -> void:
	var t0 := Time.get_ticks_msec()
	w = WorldRegistry.create(a.id) as OpenWorld
	if w == null: w = OpenWorld.new(); w.world_id = a.id # not in the menu (selftest)
	root.add_child(w)
	var frames := 0; var t1 := Time.get_ticks_msec()
	await w.build()
	var ms := Time.get_ticks_msec() - t1
	check(ms < 2500, "load time on this Mac", "%d ms" % ms)
	await physics_frame
	await physics_frame
	space = w.get_world_3d().direct_space_state
	ray.collision_mask = 1
	if "geo" in a.parts: _edges(); _junctions(); _verges(); await _ground(); await _resets(); _places()
	if "drive" in a.parts: await _drive()
	if "budget" in a.parts: await _budget()
	print("%s: %s, %d failed, %.1f s" % [a.id, "PASS" if fails == 0 else "FAILED", fails, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if fails > 0 else 0)

## [height, surface] under p, or [] without ground.
func hit(p: Vector3, up := 1.5, down := 3.0) -> Array:
	ray.from = p + Vector3.UP * up; ray.to = p + Vector3.DOWN * down
	var h := space.intersect_ray(ray)
	return [] if h.is_empty() else [h.position.y, int(h.collider.get_meta("surface", -1)), h.collider.name]

func _edges() -> void:
	var worst := 0.0; var wstep := 0.0; var miss := 0; var bad := 0; var n := 0; var km := 0.0; var where := ""; var steep := 0.0; var seam := 0
	for e: Dictionary in w._d.edges:
		km += e.L / 1000.0
		var p: PackedVector3Array = e.p; var m := p.size(); var ds: float = e.L / (m - 1)
		var s0: float = maxf(e.cut0, 6.0) if e.cut0 < 0.5 else e.cut0 + 0.1; var s1: float = e.L - (6.0 if e.cut1 < 0.5 else e.cut1 + 0.1)
		for f: float in [-0.93, -0.5, 0.0, 0.5, 0.93]:
			var s := s0; var ph := 0.0; var pe := 0.0; var first := true
			while s < s1:
				var u := s / ds; var i := mini(int(u), m - 2); u -= i
				var c := p[i].lerp(p[i + 1], u); var t := (p[i + 1] - p[i]).normalized(); var r := Vector3(-t.z, 0, t.x).normalized()
				var lat: float = f * e.hw
				var q := c + r * lat; q.y = c.y - lat * lerpf(e.bank[i], e.bank[i + 1], u)
				var h := hit(q)
				if h.is_empty() or h[1] != int(e.surface):
					var h2 := hit(q + r * 0.01)
					if not h2.is_empty() and h2[1] == int(e.surface): h = h2; seam += 1
				n += 1; steep = maxf(steep, absf(t.y))
				if h.is_empty(): miss += 1; where = "%s s=%.0f" % [e.name, s]
				else:
					if a.v == "1" and (h[1] != int(e.surface) or absf(h[0] - q.y) > 0.03): print("   E %s s=%.1f/%.1f cut %.1f %.1f lat=%.2f dh=%.1f mm %s" % [e.name, s, e.L, e.cut0, e.cut1, lat, (h[0] - q.y) * 1000, h[2]])
					if h[1] != int(e.surface): bad += 1; where = "%s s=%.0f lat=%.1f is %s" % [e.name, s, lat, h[2]]
					worst = maxf(worst, absf(h[0] - q.y))
					if not first:
						var st := absf((h[0] - ph) - (q.y - pe))
						if st > wstep: wstep = st; if st > 0.03: where = "%s s=%.0f lat=%.1f" % [e.name, s, lat]
					ph = h[0]; pe = q.y; first = false
				s += 1.0
	check(miss == 0 and bad == 0 and seam < 5 and wstep < 0.03 and worst < 0.06, "road edges", "%.1f km, %d rays, %d misses, %d wrong surface, %d seam rays, worst step %.1f mm, worst height error %.1f mm, steepest %.1f %% %s" % [km, n, miss, bad, seam, wstep * 1000, worst * 1000, steep * 100, where])

func _arm(node: Dictionary, i: int) -> Dictionary:
	var e: Dictionary = w._d.edges[int(node.arms[i][0])]
	var at_a := int(node.arms[i][1]) == 0
	var p: PackedVector3Array = e.p; var o := Vector3(node.p[0], node.p[1], node.p[2])
	var q := p[mini(int(12.0 / 2.0), p.size() - 1)] if at_a else p[maxi(p.size() - 7, 0)]
	var u := (q - o); u.y = 0.0
	return {"e": e, "id": int(node.arms[i][0]), "at_a": at_a, "u": u.normalized(), "cut": float(e.cut0 if at_a else e.cut1), "lane": float(e.hw) / (2.0 * float(e.lanes))}

## Lane path from arm i into arm j (drive on the right). ext = metres on the arms before and after the junction.
func _path(node: Dictionary, i: int, j: int, step: float) -> PackedVector3Array:
	var o := Vector3(node.p[0], node.p[1], node.p[2]); var A := _arm(node, i); var B := _arm(node, j)
	var ra := Vector3(-A.u.z, 0, A.u.x); var rb := Vector3(-B.u.z, 0, B.u.x)
	var p0: Vector3 = o + A.u * A.cut - ra * A.lane; var p3: Vector3 = o + B.u * B.cut + rb * B.lane
	var d := p0.distance_to(p3) * 0.36
	var da := d; var db := d
	var x: Variant = Geometry2D.line_intersects_line(Vector2(p0.x, p0.z), Vector2(A.u.x, A.u.z), Vector2(p3.x, p3.z), Vector2(B.u.x, B.u.z))
	if x != null:
		var ta: float = (Vector2(p0.x, p0.z) - (x as Vector2)).dot(Vector2(A.u.x, A.u.z)); var tb: float = (Vector2(p3.x, p3.z) - (x as Vector2)).dot(Vector2(B.u.x, B.u.z))
		if ta > 0.0 and tb > 0.0 and maxf(ta, tb) < 40.0: da = ta * 0.62; db = tb * 0.62
	var c := Curve3D.new()
	c.add_point(p0, Vector3.ZERO, -A.u * da); c.add_point(p3, -B.u * db, Vector3.ZERO)
	c.bake_interval = 0.25
	var out := PackedVector3Array(); var s := 0.0
	while s <= c.get_baked_length(): out.append(c.sample_baked(s)); s += step
	return out

func _junctions() -> void:
	var n := 0; var moves := 0; var miss := 0; var wstep := 0.0; var worst := 0.0; var bad := 0; var where := ""; var kinds := {}; var tilt := 0.0
	for node: Dictionary in w._d.nodes:
		if node.arms.size() < 2: continue
		n += 1; kinds[node.arms.size()] = kinds.get(node.arms.size(), 0) + 1; tilt = maxf(tilt, Vector2(node.g[0], node.g[1]).length())
		var ok := {}
		for i in node.arms.size(): ok[int(w._d.edges[int(node.arms[i][0])].surface)] = true
		for i in node.arms.size():
			for j in node.arms.size():
				if i == j: continue
				moves += 1
				var ph := 0.0; var pe := 0.0; var first := true
				for q in _path(node, i, j, 0.25):
					q.y = node.p[1] + node.g[0] * (q.x - node.p[0]) + node.g[1] * (q.z - node.p[2])
					var h := hit(q)
					if h.is_empty(): miss += 1; where = node.name; continue
					if not ok.has(h[1]): bad += 1; where = "%s %s" % [node.name, h[2]]
					worst = maxf(worst, absf(h[0] - q.y))
					if a.v == "1" and absf(h[0] - q.y) > 0.012: print("   J %s %d>%d r=%.1f dh=%.1f mm %s" % [node.name, i, j, Vector2(q.x - node.p[0], q.z - node.p[2]).length(), (h[0] - q.y) * 1000, h[2]])
					if not first: wstep = maxf(wstep, absf((h[0] - ph) - (q.y - pe)))
					ph = h[0]; pe = q.y; first = false
	check(miss == 0 and bad == 0 and wstep < 0.03 and worst < 0.03, "junction movements", "%d junctions %s, %d movements, %d misses, %d wrong surface, worst step %.1f mm, worst height error %.1f mm, steepest plane %.1f %% %s" % [n, kinds, moves, miss, bad, wstep * 1000, worst * 1000, tilt * 100, where])

## Straight across the road and 14 m out on both sides: joining or leaving anywhere is smooth.
func _verges() -> void:
	var wstep := 0.0; var miss := 0; var n := 0; var where := ""; var kerb := 0.0; var over := 0
	for e: Dictionary in w._d.edges:
		var p: PackedVector3Array = e.p; var m := p.size()
		for i in range(8, m - 8, 5):
			var s: float = i * e.L / (m - 1)
			var skip := false
			for z: Array in e.bridge + e.tunnel: if s > z[0] - 14.0 and s < z[1] + 14.0: skip = true
			if skip: continue
			var t := (p[i + 1] - p[i]).normalized(); var r := Vector3(-t.z, 0, t.x).normalized()
			for sg: float in [-1.0, 1.0]:
				var x := 0.03; var ph := 1e9; var pd := 0.0 # not a multiple of 0.25: a ray exactly on a shared edge can slip through
				while x < float(e.hw) + float(e.walk) + 5.0:
					var q := p[i] + r * sg * x; q.y -= sg * minf(x, e.hw) * e.bank[i]
					var h := hit(q, 3.0, 6.0)
					n += 1
					if h.is_empty(): miss += 1; where = "%s s=%.0f x=%.1f" % [e.name, s, sg * x]
					elif ph < 1e8:
						var st := absf(h[0] - ph - pd)
						if e.walk > 0.0:
							kerb = maxf(kerb, st)
							if a.v == "1" and st > 0.2: print("   K %s s=%.0f/%.0f x=%.2f %.0f mm y %.2f > %.2f %s" % [e.name, s, e.L, sg * x, st * 1000, ph - p[i].y, h[0] - p[i].y, h[2]])
						elif st > 0.12:
							over += 1
							if a.v == "1": print("   V %s s=%.0f x=%.2f kink %.0f mm %s" % [e.name, s, sg * x, st * 1000, h[2]])
						if e.walk <= 0.0 and st > wstep: wstep = st; where = "%s s=%.0f x=%.1f" % [e.name, s, sg * x]
						pd = h[0] - ph
					if not h.is_empty(): ph = h[0]
					x += 0.25
	check(miss == 0 and wstep < 0.12 and kerb < 0.2, "road shoulders", "%d rays, %d misses, worst kink per 0.25 m %.0f mm, %d over 120 mm, kerb %.0f mm %s" % [n, miss, wstep * 1000, over, kerb * 1000, where])

func _ground() -> void:
	var n := 0; var miss := 0; var worst := 0.0; var where := Vector3.ZERO; var by := {}
	while n < 6000:
		var p := Vector3(rng.randf_range(-1500, 1500), 0, rng.randf_range(-1500, 1500)); p.y = w.terrain_height(p)
		var r := w.nearest_road(p)
		if r.dist < 14.0 or w.in_tunnel(p): continue
		n += 1
		if n % 20 == 0: await physics_frame # see OpenWorld.focus_at
		w.focus_at(p)
		ray.from = p + Vector3.UP * 0.4; ray.to = p + Vector3.DOWN * 2.0
		var h := space.intersect_ray(ray)
		if h.is_empty(): miss += 1; where = p; continue
		var sf := int(h.collider.get_meta("surface")); by[sf] = by.get(sf, 0) + 1
		if sf == 5: continue
		if absf(h.position.y - p.y) > worst: worst = absf(h.position.y - p.y); where = p
	check(miss < 8 and worst < 0.10, "ground collision = visible ground", "%d points, %d misses, worst %.1f mm, surfaces %s, at %s" % [n, miss, worst * 1000, by, where])

func _pose_ok(x: Transform3D) -> String:
	if not x.basis.is_finite() or absf(x.basis.determinant() - 1.0) > 0.01: return "bad basis"
	if x.basis.y.y < 0.93: return "tilted"
	if w.is_out_of_world(x.origin): return "out of world"
	for c: Vector3 in [Vector3(0.8, 0, -1.35), Vector3(-0.8, 0, -1.35), Vector3(0.8, 0, 1.35), Vector3(-0.8, 0, 1.35)]:
		var h := hit(x * c, 0.8, 1.0)
		if h.is_empty(): return "no ground"
		if absf(h[0] - (x * c).y) > 0.16: return "wheel %.2f m off the ground" % (h[0] - (x * c).y)
	w.focus_at(x.origin)
	var s := BoxShape3D.new(); s.size = Vector3(1.9, 1.0, 4.5)
	var q := PhysicsShapeQueryParameters3D.new(); q.shape = s; q.collision_mask = 1; q.transform = x * Transform3D(Basis.IDENTITY, Vector3(0, 0.95, 0))
	for h in space.intersect_shape(q, 8): return "inside %s" % h.collider.name
	return ""

func _resets() -> void:
	var bad := 0; var why := ""; var us := 0; var far := 0.0
	for i in 500:
		if i % 20 == 0: await physics_frame
		var p := Vector3(rng.randf_range(-1530, 1530), rng.randf_range(0, 80), rng.randf_range(-1530, 1530)); var f := Vector3(rng.randf() - 0.5, 0, rng.randf() - 0.5).normalized()
		var t := Time.get_ticks_usec(); var x := w.road_transform(p, f); us += Time.get_ticks_usec() - t
		var r := w.nearest_road(x.origin); far = maxf(far, r.dist - r.width * 0.5)
		var s := _pose_ok(x)
		if s == "" and r.dist > r.width * 0.5: s = "not on the road"
		if s == "" and absf(r.dir.dot(f)) > 0.05 and signf((-x.basis.z).dot(f)) < 0.0: s = "faces the wrong way"
		if s != "": bad += 1; why = "%s from %s -> %s" % [s, p, x.origin]
	check(bad == 0, "road_transform", "500 random points, %d bad, %.0f us each %s" % [bad, us / 500.0, why])
	bad = 0; why = ""; var s0 := 0.0
	while s0 < w.track_length:
		await physics_frame
		var x := w.respawn_transform(s0); var tp := w.track_position(x.origin); var s := _pose_ok(x)
		if s == "" and (absf(tp.lateral) > 0.6 or absf(wrapf(tp.s - s0, -w.track_length / 2, w.track_length / 2)) > 3.0): s = "track_position disagrees"
		if s != "": bad += 1; why = "%s at %.0f" % [s, s0]
		s0 += 25.0
	check(bad == 0, "main route", "%.2f km, %d bad %s" % [w.track_length / 1000.0, bad, why])

func _places() -> void:
	var l := w.places(); var bad := 0; var why := ""
	for q in l:
		var s := _pose_ok(q.transform)
		if s != "": bad += 1; why += " %s: %s" % [q.name, s]
	check(bad == 0 and l.size() >= 4 and l.size() <= 8, "places", "%d%s" % [l.size(), why])
	check(w.map_lines().size() == w._d.edges.size() and w.map_bounds().size.x > 3000.0 and w.minimap_points().size() > 100, "map")
	check(_pose_ok(w.spawn_transform()) == "", "spawn", _pose_ok(w.spawn_transform()))

# ---------------------------------------------------------------- real car
var car: RigidBody3D
var hits: Array = []

func _drive() -> void:
	car = (load("res://vehicle/vehicle.tscn") as PackedScene).instantiate()
	root.add_child(car)
	car.connect("impact", func(s: float, at: Vector3) -> void: hits.append([snappedf(s, 0.1), at.round()]))
	var list: Array = []
	for node: Dictionary in w._d.nodes:
		if node.arms.size() < 3: continue
		for i in node.arms.size(): for j in node.arms.size(): if i != j: list.append([node, i, j])
	var turn := {"left": 0, "straight": 0, "right": 0}; var bad := 0; var why := ""; var kick := 0.0; var err := 0.0; var runs := 0; var air := 0
	for z in int(a.turns): # spread over all junctions, balanced over the three movements
		var want: String = ["left", "straight", "right"][z % 3]; var pick: Array = []
		for k in list.size():
			var c: Array = list[(k + z * 7) % list.size()]; var A := _arm(c[0], c[1]); var B := _arm(c[0], c[2])
			var ang := rad_to_deg((-A.u as Vector3).signed_angle_to(B.u, Vector3.DOWN)); var kd := "straight" if absf(ang) < 30.0 else ("right" if ang > 0.0 else "left")
			if kd == want: pick = c; list.remove_at((k + z * 7) % list.size()); break
		if pick.is_empty(): continue
		turn[want] += 1; runs += 1
		var r: Dictionary = await _run_turn(pick[0], pick[1], pick[2])
		kick = maxf(kick, r.kick); err = maxf(err, r.err); air += r.air
		if not r.done or not hits.is_empty() or r.err > 2.6: bad += 1; why += " %s %s: done %s err %.1f hits %s;" % [pick[0].name, want, r.done, r.err, hits.slice(0, 2)]
	check(bad == 0 and kick < 1.6, "real car through junctions", "%d runs %s, worst line error %.2f m, worst vertical jolt %.2f g, %d ticks airborne%s" % [runs, turn, err, kick, air, why])
	# leave the road at speed at every place and come back
	bad = 0; why = ""; var dist := 0.0
	for q: Dictionary in w.places():
		hits.clear(); car.call("reset_to", q.transform); car.linear_velocity = -q.transform.basis.z * 14.0; var p0: Vector3 = q.transform.origin
		for t in 720:
			car.set("throttle", 0.7); car.set("steer", 0.25 if t < 300 else -0.35); car.set("brake", 0.0)
			await physics_frame
			var c := car.global_position
			dist += p0.distance_to(c); p0 = c
			if w.is_out_of_world(c) or c.y < w.terrain_height(c) - 0.6 and not w.in_tunnel(c): bad += 1; why += " fell at %s %s" % [q.name, c]; break
	# streets end at a wall soon: such a world lowers the mean distance with info.offroad_min (not under 10 m)
	var least := maxf(w._d.info.get("offroad_min", 50.0), 10.0); var mean := dist / w.places().size()
	check(bad == 0 and mean > least, "real car off the road", "%d places, mean %.0f m, at least %.0f m needed%s%s" % [w.places().size(), mean, least, " (LOWERED by the world, default 50)" if least < 50.0 else "", why])
	car.queue_free(); await physics_frame

func _run_turn(node: Dictionary, i: int, j: int) -> Dictionary:
	var A := _arm(node, i); var B := _arm(node, j); var path := PackedVector3Array()
	for q: Array in [[A, true], [B, false]]:
		if not q[1]: path.append_array(_path(node, i, j, 1.0))
		var e: Dictionary = q[0].e; var p: PackedVector3Array = e.p; var m := p.size(); var ds: float = e.L / (m - 1); var len := minf(62.0 if q[1] else 45.0, e.L - e.cut0 - e.cut1 - 4.0)
		var k := int(len)
		for z in k:
			var d: float = q[0].cut + (len - z if q[1] else z + 1.0); var s: float = d if q[0].at_a else e.L - d
			var f := clampi(int(s / ds), 0, m - 2); var c := p[f].lerp(p[f + 1], s / ds - f); var t := (p[f + 1] - p[f]).normalized()
			if q[0].at_a == q[1]: t = -t
			var r := Vector3(-t.z, 0, t.x).normalized(); path.append(c + r * q[0].lane)
	var dir := (path[4] - path[0]).normalized(); w.focus_at(path[0])
	hits.clear(); car.call("reset_to", Transform3D(Basis.looking_at(dir, Vector3.UP), path[0] + Vector3.UP * 0.1)); car.linear_velocity = dir * 9.0
	var at := 0; var kick := 0.0; var err := 0.0; var pv := Vector3.ZERO; var air := 0
	for t in 120 * 22:
		await physics_frame
		var c := car.global_position; var v := car.linear_velocity.length()
		while at < path.size() - 1 and Vector2(path[at + 1].x - c.x, path[at + 1].z - c.z).length() < Vector2(path[at].x - c.x, path[at].z - c.z).length(): at += 1
		if at >= path.size() - 8: return {"done": true, "kick": kick, "err": err, "air": air}
		var tg := path[mini(at + int(4.0 + v * 0.35), path.size() - 1)]; var l := car.global_transform.affine_inverse() * tg
		car.set("steer", clampf(atan2(l.x, -l.z) * 2.6, -1, 1))
		var turn := absf((path[mini(at + 12, path.size() - 1)] - path[mini(at + 8, path.size() - 1)]).signed_angle_to(path[mini(at + 4, path.size() - 1)] - path[at], Vector3.UP)); var vt := lerpf(16.0, 7.0, clampf(turn * 2.2, 0, 1))
		car.set("throttle", clampf((vt - v) * 0.4, 0, 0.6)); car.set("brake", clampf((v - vt) * 0.25, 0, 0.7))
		if t > 60:
			err = maxf(err, Vector2(path[at].x - c.x, path[at].z - c.z).length())
			kick = maxf(kick, absf((car.linear_velocity - pv).dot(car.global_basis.y)) * 120.0 / 9.81)
			var g := 0
			for q: Variant in car.get("wheels"): g += 1 if q.grounded else 0
			if g < 3: air += 1
		pv = car.linear_velocity
	return {"done": false, "kick": kick, "err": err, "air": air}

# ---------------------------------------------------------------- budgets

func _budget() -> void:
	if DisplayServer.get_name() == "headless": print("SKIP  budgets: needs a window"); return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var cam := Camera3D.new(); cam.far = 12000.0; cam.near = 0.2; cam.fov = 60; root.add_child(cam); cam.current = true
	var pts: Array[Transform3D] = []
	for q in w.places(): pts.append(q.transform)
	for i in 14: pts.append(w.respawn_transform(w.track_length * i / 14.0))
	for i in 10: pts.append(w.road_transform(Vector3(rng.randf_range(-1300, 1300), 20, rng.randf_range(-1300, 1300)), Vector3(rng.randf() - 0.5, 0, rng.randf() - 0.5)))
	w.set_time_of_day(int(a.tod) if a.tod != "" else int(WorldRegistry.find(a.id).get("default_time", 0)))
	for q in 3:
		w.set_quality(q)
		var tr: Array[float] = []; var dr: Array[float] = []; var wt := Vector3.ZERO; var wd := Vector3.ZERO
		for x in pts:
			var pos := x * Vector3(0, 2.1, 6.2)
			cam.global_transform = Transform3D(Basis.looking_at((x * Vector3(0, 0.95, -2) - pos).normalized()), pos)
			for i in 5: await process_frame; RenderingServer.force_draw(false)
			var t := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0; var d := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
			if tr.is_empty() or t > tr.max(): wt = x.origin
			if dr.is_empty() or d > dr.max(): wd = x.origin
			tr.append(t); dr.append(d)
		var mt: float = tr.max(); var md: float = dr.max(); tr.sort(); dr.sort()
		check(mt <= LIMIT[q][0] and md <= LIMIT[q][1], "budget %s" % ["low", "medium", "high"][q], "%d views, triangles median %dk max %dk of %dk at %s, draws median %d max %d of %d at %s, shadow pass included, car not" % [pts.size(), tr[tr.size() / 2], mt, LIMIT[q][0], wt.round(), dr[dr.size() / 2], md, LIMIT[q][1], wd.round()])
