extends SceneTree
## Drives the bus (10.5 m long, 2.5 m wide) along the main route of an open world, both ways if asked, and turns it round at the bus stand.
## tools/heavy.sh godot --headless --fixed-fps 120 -s res://tests/open_world_bus_test.gd -- id=hills [part=1/3] [back=1] [stand=x/z]
## part=2/3: only the second third of the route. Fails on any knock, when the bus leaves the road by more than 1.5 m, and when it does not arrive.
const Registry := preload("res://vehicle/registry.gd")
const DT := 1.0 / 120.0
var a := {"id": "hills", "part": "1/1", "back": "0", "stand": "", "v": "0"}
var bus: RigidBody3D
var w: OpenWorld
var hits: Array[String] = []
var fails := 0
var _s := 0.0

func _initialize() -> void:
	for q in OS.get_cmdline_user_args():
		var kv := q.split("=")
		if kv.size() == 2: a[kv[0]] = kv[1]
	_run.call_deferred()

func _check(what: String, good: bool, note: String) -> void:
	fails += 0 if good else 1
	print("  %s %-34s %s" % ["ok  " if good else "FAIL", what, note])

func _run() -> void:
	w = OpenWorld.new(); w.world_id = a.id
	root.add_child(w)
	await w.build()
	bus = Registry.make(Registry.find("bus"))
	root.add_child(bus)
	bus.impact.connect(func(v: float, _p: Vector3) -> void: hits.append("%.1f m/s at s=%.0f (%.0f, %.0f)" % [v, _s, bus.position.x, bus.position.z]))
	if a.stand != "": await _stand()
	else:
		var f := (a.part as String).split("/")
		var n := f[1].to_int(); var L := w.track_length
		await _route(L * (f[0].to_int() - 1) / n, L / n + 12.0, -1.0 if a.back == "1" else 1.0)
	print("RESULT: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)

## Point on the route in the lane of somebody driving in direction d: right of the centre line, the outer wheels 1.4 m from the edge of a ghat road.
const LANE := 1.25
func _at(s: float, d: float) -> Vector3:
	var x: Transform3D = w.respawn_transform(wrapf(s, 0.0, w.track_length))
	return x.origin + x.basis.x * LANE * d

func _bend(s: float) -> float:
	var p := _at(s - 6.0, 1.0); var q := _at(s, 1.0); var r := _at(s + 6.0, 1.0)
	return Vector2(q.x - p.x, q.z - p.z).angle_to(Vector2(r.x - q.x, r.z - q.z)) / 6.0

func _hold(v: float) -> void:
	bus.throttle = clampf((v - bus.forward_speed) * 0.5 + 0.1, 0.0, 1.0)
	bus.brake = clampf((bus.forward_speed - v - 0.7) * 0.25, 0.0, 1.0)

func _steer_to(p: Vector3) -> void:
	var aim := bus.global_transform.affine_inverse() * p
	var v: float = bus.speed; var lim: float = minf(bus.spec.steer_max, bus.spec.wheelbase * bus.spec.steer_lat / maxf(v * v, 1.0) + bus.spec.steer_grip_angle) # full lock shrinks with speed
	bus.steer = clampf(atan(2.0 * aim.x / maxf(aim.x * aim.x + aim.z * aim.z, 1.0) * bus.spec.wheelbase * (1.0 + v * v / 1100.0)) / lim, -1.0, 1.0)

func _route(from: float, metres: float, d: float) -> void:
	if d < 0.0: from = wrapf(from + metres, 0.0, w.track_length)
	var x: Transform3D = w.respawn_transform(from)
	x.origin = _at(from, d)
	if d < 0.0: x.basis = x.basis.rotated(x.basis.y, PI)
	w.focus_at(x.origin); bus.reset_to(x); hits.clear()
	_s = from
	var done := 0.0; var t := 0; var out := -9.0; var where := 0.0; var roll := 0.0; var top := 0.0; var slow := 1e9; var hairpins := 0; var inside := false; var low := 99.0
	while done < metres and t < 120 * 700:
		var tp: Dictionary = w.track_position(bus.global_position, _s)
		done += d * wrapf(float(tp.s) - _s, -w.track_length * 0.5, w.track_length * 0.5)
		_s = tp.s
		var o := absf(tp.lateral) + 1.25 - float(tp.width) * 0.5
		if o > out: out = o; where = _s
		if t % 4 == 0:
			var v := 14.0
			for k in 10:
				var q := 2.0 + k * k * 0.7
				v = minf(v, sqrt(2.0 / maxf(absf(_bend(_s + d * q)), 1e-4) + 2.0 * 1.5 * q))
			bus.set_meta("v", v)
			var b := absf(_bend(_s)) > 1.0 / 30.0
			if b and not inside: hairpins += 1; low = 99.0
			if inside and not b: slow = minf(slow, low)
			if b: low = minf(low, bus.speed)
			inside = b
		if a.v == "1" and t % 60 == 0: print("   s=%.0f lateral %.2f lane %.2f speed %.1f want %.1f steer %.2f slope %.2f" % [_s, tp.lateral, w.track_position(_at(_s, d), _s).lateral, bus.speed, bus.get_meta("v"), bus.steer, bus.global_basis.z.y])
		_hold(bus.get_meta("v"))
		var aim := _at(_s + d * (5.5 + bus.speed * 0.45), d)
		# like a driver: when the bus runs wide of its lane, steer back
		var here := _at(_s, d); var off := bus.global_basis.x.dot(bus.global_position - here)
		_steer_to(aim - bus.global_basis.x * clampf(off, -1.5, 1.5) * 0.7)
		await physics_frame
		t += 1
		roll = maxf(roll, absf(rad_to_deg(asin(clampf(bus.global_basis.x.y, -1.0, 1.0))))); top = maxf(top, bus.speed)
	print("%s route %.0f m from s=%.0f %s: %.0f s, top %.0f km/h, %d tight bends, slowest in one %.0f km/h, roll %.1f deg" % [a.id, done, from, "forwards" if d > 0.0 else "backwards", t * DT, top * 3.6, hairpins, slow * 3.6 if slow < 1e8 else 0.0, roll])
	_check("arrives", done >= metres, "%.0f of %.0f m" % [done, metres])
	_check("hits nothing", hits.is_empty(), str(hits.slice(0, 5)))
	_check("stays on the road", out < 1.5, "outer side %.2f m beyond the asphalt edge at most, at s=%.0f" % [out, where])

## A full circle on the bus stand at full lock.
func _stand() -> void:
	var f := (a.stand as String).split_floats("/")
	var c := Vector3(f[0], 0, f[1]); c.y = w.terrain_height(c) + 0.1
	var yaw := f[2] if f.size() > 2 else 0.0
	var b := Basis(Vector3.UP, -deg_to_rad(yaw))
	w.focus_at(c); bus.reset_to(Transform3D(b, c - b.x * 7.0)); hits.clear()
	var turned := 0.0; var last := bus.global_basis.z; var lo := 1e9; var hi := -1e9; var t := 0
	while absf(turned) < TAU and t < 120 * 90:
		bus.steer = 1.0; _hold(3.0)
		await physics_frame
		t += 1; turned += last.signed_angle_to(bus.global_basis.z, Vector3.UP); last = bus.global_basis.z
		lo = minf(lo, bus.position.y); hi = maxf(hi, bus.position.y)
	_check("turns round in one go", absf(turned) >= TAU, "%.0f degrees in %.0f s" % [rad_to_deg(absf(turned)), t * DT])
	_check("hits nothing", hits.is_empty(), str(hits.slice(0, 5)))
	_check("level ground", hi - lo < 0.25, "%.2f m between highest and lowest" % (hi - lo))
