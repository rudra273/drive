extends SceneTree
## Drives the real Vehicle round the real collision mesh (8x speed, 1/120 s steps) and looks for impacts, seam kicks and snags.
## args: vmax=78 lat=0 from=0 to=7013 wall=1 (also grinds along barriers)
const X := 8.0
var a := {"vmax": 78.0, "lat": 0.0, "from": 0.0, "to": 7005.0, "wall": 1.0}
var w: World
var v: RigidBody3D
var impacts: Array = []

func _initialize() -> void:
	for q in OS.get_cmdline_user_args():
		var kv := q.split("=")
		if kv.size() == 2: a[kv[0]] = kv[1].to_float()
	_run()

func _run() -> void:
	Engine.physics_ticks_per_second = int(120 * X)
	Engine.time_scale = X
	Engine.max_physics_steps_per_frame = 64
	w = load("res://world/world.tscn").instantiate()
	root.add_child(w)
	await w.build()
	v = load("res://vehicle/vehicle.tscn").instantiate()
	root.add_child(v)
	v.connect("impact", func(s: float, at: Vector3) -> void: impacts.append([s, at]))
	await physics_frame
	await _lap()
	if a.wall > 0.0: await _walls()
	quit()

func _place(s: float, lat: float, speed: float, yaw := 0.0) -> void:
	var x := w.respawn_transform(s)
	x.origin = x * Vector3(lat, 0, 0)
	x.basis = x.basis * Basis(Vector3.UP, yaw)
	v.reset_to(x)
	v.linear_velocity = -x.basis.z * speed

func _curv(s: float) -> float:
	var p := w.respawn_transform(s - 8.0).origin; var q := w.respawn_transform(s).origin; var r := w.respawn_transform(s + 8.0).origin
	return Vector2(q.x - p.x, q.z - p.z).angle_to(Vector2(r.x - q.x, r.z - q.z)) / 8.0

func _lap() -> void:
	_place(a.from, a.lat, 0.0)
	var s: float = a.from
	var done := 0.0
	var ticks := 0; var stuck := 0
	var top := 0.0; var maxl := 0.0; var pvy := 0.0; var pv := Vector3.ZERO
	var kicks: Array = []; var air := 0; var offroad := 0; var hist: Array[float] = []
	impacts.clear()
	while done < a.to - a.from and ticks < 120 * 420:
		await physics_frame
		ticks += 1
		var p := v.global_position
		var tp := w.track_position(p, s)
		var ds: float = tp.s - s
		if ds < -w.track_length * 0.5: ds += w.track_length
		elif ds > w.track_length * 0.5: ds -= w.track_length
		done += ds; s = tp.s
		var sp := v.linear_velocity.length()
		top = maxf(top, sp); maxl = maxf(maxl, absf(tp.lateral - a.lat))
		if absf(tp.lateral) > tp.width * 0.5: offroad += 1
		# speed plan from curvature ahead
		var vt: float = a.vmax
		for k in 14:
			var d := 4.0 + k * k * 1.6
			var c := absf(_curv(s + d))
			vt = minf(vt, sqrt(pow(sqrt(7.0 / maxf(c, 1e-4)), 2.0) + 2.0 * 6.0 * d))
		v.set("throttle", clampf((vt - sp) * 0.5, 0.0, 1.0)); v.set("brake", clampf((sp - vt) * 0.25, 0.0, 1.0))
		var look := 6.0 + sp * 0.42
		var tg := w.respawn_transform(s + look) * Vector3(a.lat, 0, 0)
		var lp := v.global_transform.affine_inverse() * tg
		v.set("steer", clampf(atan2(lp.x, -lp.z) * 2.6, -1.0, 1.0))
		# vertical kick: acceleration of the body along its up axis over one tick, beyond what the road shape needs
		var vy := v.linear_velocity.dot(v.global_basis.y)
		var g := (v.linear_velocity - pv).dot(v.global_basis.y) * 120.0 / 9.81
		if ticks > 240:
			hist.append(absf(g))
			if absf(g) > 1.2: kicks.append([snappedf(g, 0.1), int(s), int(sp * 3.6)])
			var gr := 0
			for q in v.get("wheels"): gr += 1 if q.grounded else 0
			if gr < 3: air += 1
		pv = v.linear_velocity
		stuck = stuck + 1 if sp < 1.0 and ticks > 480 else 0
		if stuck > 360: print("STUCK at s=", s); break
	hist.sort()
	print("LAP lat=%.1f: %.0f m in %.1f s, top %.0f km/h, max lateral error %.2f m, off-road ticks %d, airborne ticks %d" % [a.lat, done, ticks / 120.0, top * 3.6, maxl, offroad, air])
	print("  vertical g: median %.3f  p99 %.3f  max %.3f  kicks>1.2g %d %s" % [hist[hist.size() / 2], hist[int(hist.size() * 0.99)], hist[-1], kicks.size(), kicks.slice(0, 8)])
	print("  impacts %d %s" % [impacts.size(), impacts.slice(0, 5)])

func _walls() -> void:
	# lean on every barrier type at 100 km/h, 8 degrees: must slide along, not stop, spin over or pass through
	for t: Array in [["stone wall", 760.0, 1.0], ["guard rail", 3010.0, -1.0], ["parapet R", 1800.0, 1.0], ["parapet L", 1800.0, -1.0], ["tunnel wall", 4600.0, 1.0], ["rail into hairpin", 2560.0, 1.0]]:
		impacts.clear()
		_place(t[1], t[2] * 2.0, 28.0, -t[2] * 0.14)
		var s: float = t[1]; var worst := 0.0; var pv := 28.0; var out := 0.0; var up := 1.0
		for k in 300:
			await physics_frame
			v.set("throttle", 0.4); v.set("brake", 0.0); v.set("steer", t[2] * 0.12)
			var tp := w.track_position(v.global_position, s); s = tp.s
			var sp := v.linear_velocity.length()
			if k > 5: worst = maxf(worst, pv - sp)
			pv = sp; out = maxf(out, absf(tp.lateral) - tp.width * 0.5); up = minf(up, v.global_basis.y.y)
		print("WALL %-18s travelled %.0f m, end %.0f km/h, worst speed loss in a tick %.1f km/h, max beyond edge %.2f m, min up %.2f, impacts %d" % [t[0], s - t[1], pv * 3.6, worst * 3.6, out, up, impacts.size()])
