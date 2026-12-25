extends SceneTree
## Headless checks of the circuit geometry. tools/heavy.sh godot --headless -s res://tests/world_test.gd
var fails := 0
var w: World
var space: PhysicsDirectSpaceState3D

func _ck(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: fails += 1

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))

func _surf(h: Dictionary) -> int:
	return int(h.collider.get_meta("surface", -1)) if not h.is_empty() else -1

func _initialize() -> void: _run()

func _run() -> void:
	w = load("res://world/world.tscn").instantiate()
	root.add_child(w)
	var prog: Array[float] = []
	w.progress.connect(func(p: float) -> void: prog.append(p))
	var t0 := Time.get_ticks_msec()
	await w.build()
	print("build ms (headless) ", Time.get_ticks_msec() - t0)
	await physics_frame
	await physics_frame
	space = w.get_world_3d().direct_space_state
	_ck(prog.size() >= 5 and prog[-1] == 1.0, "progress emitted up to 1.0")
	# --- centreline
	var c := w.centerline
	var L := w.track_length
	_ck(L > 5000.0 and L < 7100.0, "length %.0f m" % L)
	_ck(c.get_point_position(0).distance_to(c.get_point_position(c.point_count - 1)) < 0.01, "loop closed")
	_ck(absf(c.get_baked_length() - L) < 20.0, "Curve3D length %.1f vs %.1f" % [c.get_baked_length(), L])
	var minr := 1e9; var maxg := 0.0; var maxvc := 0.0
	var N := int(L)
	var pts := PackedVector3Array()
	for i in N: pts.append(w.respawn_transform(float(i)).origin)
	for i in N:
		var a := pts[(i - 6 + N) % N]; var b := pts[i]; var d := pts[(i + 6) % N]
		var u := Vector2(b.x - a.x, b.z - a.z); var v := Vector2(d.x - b.x, d.z - b.z)
		var ang := absf(u.angle_to(v))
		if ang > 1e-5: minr = minf(minr, (u.length() + v.length()) * 0.5 / ang)
		maxg = maxf(maxg, absf(d.y - a.y) / Vector2(d.x - a.x, d.z - a.z).length())
		maxvc = maxf(maxvc, absf((d.y - b.y) / v.length() - (b.y - a.y) / u.length()) / 6.0)
	_ck(minr >= 14.0, "min radius %.1f m" % minr)
	_ck(maxg <= 0.105, "max gradient %.1f %%" % (maxg * 100.0))
	_ck(maxvc < 1.0 / 300.0, "min vertical radius %.0f m" % (1.0 / maxvc))
	# --- collider along the lap: 5 wheel paths, 0.5 m steps
	var miss := 0; var wrong := 0; var jump := 0.0; var njump := 0.0; var kink := 0.0; var off := 0.0
	var where := 0.0
	for lane: float in [-0.9, -0.5, 0.03, 0.5, 0.9]:
		var ph := NAN; var pd := NAN; var pn := Vector3.UP
		for k in int(L * 2.0):
			var x := w.respawn_transform(k * 0.5)
			var hw: float = w._hw[int(k * 0.5 / w._ds) % w._n]
			var o := x * Vector3(lane * hw, 0, 0)
			var h := _ray(o + Vector3.UP * 1.5, o - Vector3.UP * 2.0)
			if h.is_empty(): miss += 1; ph = NAN; continue
			if _surf(h) != 0:
				wrong += 1
				if wrong % 4 == 1: print('      not asphalt: s=%.1f lane %.2f surface %d %s dy %.2f' % [k * 0.5, lane, _surf(h), h.collider.name, h.position.y - o.y])
			off = maxf(off, absf(h.position.y - (o.y - 0.05)))
			if not is_nan(ph):
				var dy: float = h.position.y - ph
				if not is_nan(pd):
					if absf(dy - pd) > kink: kink = absf(dy - pd); where = k * 0.5
				jump = maxf(jump, absf(dy) / 0.5)
				pd = dy
				njump = maxf(njump, pn.angle_to(h.normal))
			ph = h.position.y; pn = h.normal
	_ck(miss == 0, "road collider hit everywhere (%d misses)" % miss)
	_ck(wrong == 0, "road surface is ASPHALT, nothing above it (%d wrong)" % wrong)
	_ck(off < 0.06, "collider vs centreline plane max %.3f m" % off)
	_ck(kink < 0.012, "max height kink over 0.5 m: %.4f m at s=%.0f" % [kink, where])
	_ck(njump < deg_to_rad(1.6), "max normal jump %.2f deg" % rad_to_deg(njump))
	# --- nothing overhead below 4.5 m, ground both sides, no holes
	var over := 0; var holes := 0; var hist := {}
	var i := 0.0
	while i < L:
		var x := w.respawn_transform(i)
		var hw: float = w._hw[int(i / w._ds) % w._n]
		for lane: float in [-0.95, 0.0, 0.95]:
			var o := x * Vector3(lane * hw, 0.05, 0)
			var hv := _ray(o, o + Vector3.UP * 4.5)
			if not hv.is_empty():
				over += 1
				print('      overhead: s=%.1f lane %.2f %s' % [i, lane, hv.collider.name])
		for lat: float in [-14.0, -11.0, -8.0, -6.5, 5.5, -5.5, 6.5, 8.0, 11.0, 14.0]:
			var o2 := x * Vector3(lat, 0, 0)
			var h := _ray(o2 + Vector3.UP * 4.0, o2 - Vector3.UP * 70.0)
			var st := int(i / w._ds)
			if h.is_empty():
				if st < w._trk.tu0 - 6 or st > w._trk.tu1 + 6: holes += 1; print('      hole: s=%.0f lat %.1f' % [i, lat])
			else: hist[_surf(h)] = hist.get(_surf(h), 0) + 1
		i += 4.0
	_ck(over == 0, "4.5 m clearance over the road (%d blocked)" % over)
	_ck(holes == 0, "ground or barrier under every point within 14 m (%d holes)" % holes)
	print("      surfaces hit beside the road: ", hist)
	_ck(hist.has(1) and hist.has(2) and hist.has(3) and hist.has(5), "kerb, gravel, grass and barrier colliders present")
	# --- spawn
	var sp := w.spawn_transform()
	var hs := _ray(sp.origin + Vector3.UP, sp.origin - Vector3.UP * 2.0)
	_ck(_surf(hs) == 0 and sp.basis.y.y > 0.98 and absf(w.track_position(sp.origin).lateral) < 0.1, "spawn on asphalt, upright, centred at s=%.0f" % w.track_position(sp.origin).s)
	_ck((-sp.basis.z).dot(w.respawn_transform(L - 4.0).origin - sp.origin) > 9.0, "spawn faces the driving direction")
	# --- track_position
	var es := 0.0; var el := 0.0; var hint := 0.0
	for k in 1400:
		var s := k * 5.0
		var lat := sin(k * 0.7) * 4.0
		var q := w.respawn_transform(s) * Vector3(lat, 0, 0)
		var r := w.track_position(q, hint)
		hint = r.s
		es = maxf(es, minf(absf(r.s - s), L - absf(r.s - s))); el = maxf(el, absf(r.lateral - lat))
		var g := w.track_position(q)
		es = maxf(es, minf(absf(g.s - s), L - absf(g.s - s)))
	_ck(es < 0.8 and el < 0.12, "track_position error s %.2f m, lateral %.3f m" % [es, el])
	var t1 := Time.get_ticks_usec()
	for k in 5000: w.track_position(sp.origin, 6990.0)
	var us := (Time.get_ticks_usec() - t1) / 5000.0
	_ck(us < 30.0, "track_position %.1f us with hint" % us)
	var tun_bad := 0; var tun_in := 0
	for tun_s in range(4560, 4732, 2):
		for tun_lat: float in [-4.0, 0.0, 4.0]:
			for up: float in [0.3, 3.0]:
				var tq := w.respawn_transform(tun_s) * Vector3(tun_lat, up, 0)
				if w.is_out_of_world(tq): tun_bad += 1
				if w.in_tunnel(tq): tun_in += 1
	_ck(tun_bad == 0 and tun_in > 300, "inside the tunnel is not out of world (%d wrong, %d in tunnel)" % [tun_bad, tun_in])
	_ck(not w.is_out_of_world(sp.origin) and w.is_out_of_world(Vector3(0, -3, 1100)), "out-of-world detection")
	_ck(w.time_names().size() == 4 and w.minimap_points().size() > 200, "times and minimap")
	for t in 3: w.set_quality(t)
	for t in 4: w.set_time_of_day(t)
	print("RESULT ", "OK" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
