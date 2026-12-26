extends SceneTree
## Bus handling, headless: flat ground first, then the real worlds with their slopes, bends and junctions.
## HEAVY_MAX=290 tools/heavy.sh godot --headless --fixed-fps 120 -s res://tests/coach_drive_test.gd [-- case case ...]
## Cases: flat, coast, and any open world id. No argument: flat, coast, country, snow. Exit code 1 when an assertion fails.

const Registry := preload("res://vehicle/registry.gd")
const Worlds := preload("res://game/worlds.gd")
const DT := 1.0 / 120.0
var bus: RigidBody3D
var fails := 0
var hits: Array[float] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var want := OS.get_cmdline_user_args()
	if want.is_empty():
		want = PackedStringArray(["flat", "coast", "country", "snow"])
	for c in want:
		print("--- ", c)
		if c == "flat":
			await _flat()
		else:
			await _world(c)
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _check(what: String, v: float, lo: float, hi: float) -> void:
	var good := v >= lo and v <= hi
	fails += 0 if good else 1
	print("  %s %-52s %9.3f  [%s .. %s]" % ["ok  " if good else "FAIL", what, v, lo, hi])


func _tick() -> void:
	await physics_frame
	if not (bus.linear_velocity.is_finite() and bus.position.is_finite() and is_finite(bus.rpm)):
		print("  FAIL NaN/inf in vehicle state")
		quit(1)
		await create_timer(9.0).timeout


func _wait(sec: float) -> void:
	for i in int(sec / DT):
		await _tick()


func _input(t: float, b: float, s: float, h := 0.0) -> void:
	bus.throttle = t
	bus.brake = b
	bus.steer = s
	bus.handbrake = h


func _new_bus() -> void:
	bus = Registry.make(Registry.find("bus"))
	root.add_child(bus)
	hits.clear()
	bus.impact.connect(func(s: float, _p: Vector3) -> void: hits.append(s))


func _hold(v: float) -> void:
	bus.throttle = clampf((v - bus.forward_speed) * 0.5 + 0.1, 0.0, 1.0)
	bus.brake = clampf((bus.forward_speed - v - 0.7) * 0.25, 0.0, 1.0)


## Most lean and least wheel load over the next `sec` seconds at speed v and steer s.
func _swing(v: float, sec: float, steer: Callable) -> Array[float]:
	var roll := 0.0
	var light := 1e9
	var side := 0.0
	var slip := 0.0
	for i in int(sec / DT):
		bus.steer = steer.call(i * DT)
		_hold(v)
		await _tick()
		roll = maxf(roll, absf(rad_to_deg(asin(bus.global_basis.x.y))))
		for w: RefCounted in bus.wheels:
			light = minf(light, w.load)
		side = maxf(side, absf(bus.accel_g.x))
		var b: Vector3 = bus.linear_velocity * bus.global_basis
		slip = maxf(slip, absf(rad_to_deg(atan2(b.x, maxf(-b.z, 1.0)))))
	return [roll, light, side, slip]


func _roll_to(kmh: float) -> void:
	_input(0, 0, 0)
	bus.reset_to(Transform3D.IDENTITY)
	await _wait(0.5)
	bus.linear_velocity = Vector3(0, 0, -kmh / 3.6)
	for i in 4:
		bus._om[i] = kmh / 3.6 / bus._rad[i]
	bus._set_gear(4 if kmh < 75.0 else 5)
	for i in 90:
		_hold(kmh / 3.6)
		await _tick()


func _flat() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(12000, 10, 12000)
	cs.shape = box
	ground.add_child(cs)
	ground.position.y = -5.0
	root.add_child(ground)
	_new_bus()
	bus.reset_to(Transform3D.IDENTITY)
	await _wait(2.0)
	_check("ride height m", bus.position.y, -0.03, 0.03)
	_check("at rest m/s", bus.speed, 0.0, 0.005)
	_check("four wheels carry the weight, share", (bus.wheels[0].load + bus.wheels[1].load + bus.wheels[2].load + bus.wheels[3].load) / (bus.mass * 9.8), 0.99, 1.01)
	_input(1, 0, 0)
	var t := 0.0
	var t50 := 0.0
	while bus.speed < 80.0 / 3.6 and t < 60.0:
		await _tick()
		t += DT
		if t50 == 0.0 and bus.speed > 50.0 / 3.6:
			t50 = t
	_check("0-50 km/h s", t50, 5.0, 11.0)
	_check("0-80 km/h s", t, 11.0, 22.0)
	while bus.speed < 100.0 / 3.6 and t < 60.0:
		await _tick()
		t += DT
	_check("0-100 km/h s", t, 20.0, 45.0)
	await _wait(60.0)
	_check("top speed km/h", bus.speed * 3.6, 105.0, 128.0)
	_check("in top gear", bus.gear, bus.spec.gears.size(), bus.spec.gears.size())
	await _roll_to(80.0)
	var p := bus.position
	_input(0, 1, 0)
	t = 0.0
	while bus.speed > 0.1 and t < 12.0:
		await _tick()
		t += DT
	_check("80-0 km/h m", bus.position.distance_to(p), 32.0, 50.0)
	_input(0, 0, 0)
	await _wait(2.0)
	_check("stands still after it", bus.speed, 0.0, 0.01)
	for kmh: float in [30.0, 60.0, 90.0]:
		await _roll_to(kmh)
		var a := await _swing(kmh / 3.6, 5.0, func(_s: float) -> float: return 1.0)
		print("  full steering at %d: %.2f g, lean %.1f deg, lightest wheel %.0f N, body slip %.1f deg" % [kmh, a[2], a[0], a[1], a[3]])
		_check("  lean deg", a[0], 0.0, 6.0)
		_check("  lightest wheel N", a[1], 2500.0, 1e6)
		_check("  body slip deg", a[3], 0.0, 12.0 if kmh > 40.0 else 25.0)
		await _roll_to(kmh)
		a = await _swing(kmh / 3.6, 9.0, func(s: float) -> float: return 1.0 if fmod(s, 3.0) < 1.5 else -1.0)
		print("  flicked left and right at %d: %.2f g, lean %.1f deg, lightest wheel %.0f N, body slip %.1f deg" % [kmh, a[2], a[0], a[1], a[3]])
		_check("  lean deg", a[0], 0.0, 7.0)
		_check("  lightest wheel N", a[1], 1000.0, 1e6)
	# with every assist off a clumsy driver may slide it, but it must stay on its wheels
	bus.esc_on = false
	bus.abs_on = false
	bus.tc_on = false
	await _roll_to(80.0)
	var worst := 0.0
	for i in 600:
		_input(0, 1.0 if i > 60 else 0.0, 1.0 if i < 240 else -1.0, 1.0 if i > 60 and i < 200 else 0.0)
		await _tick()
		worst = maxf(worst, absf(rad_to_deg(asin(clampf(bus.global_basis.x.y, -1.0, 1.0)))))
	_check("assists off, handbrake and full brake in a bend: lean", worst, 0.0, 12.0)
	bus.esc_on = true
	bus.abs_on = true
	bus.tc_on = true
	# tightest circle: must fit the junctions
	bus.reset_to(Transform3D.IDENTITY)
	_input(0, 0, 0)
	await _wait(0.5)
	var lo := Vector2(1e9, 1e9)
	var hi := -lo
	for i in 120 * 34:
		bus.steer = 1.0
		_hold(3.0)
		await _tick()
		if i > 600:
			lo = lo.min(Vector2(bus.position.x, bus.position.z))
			hi = hi.max(Vector2(bus.position.x, bus.position.z))
	_check("turning circle at walking pace, m", maxf(hi.x - lo.x, hi.y - lo.y), 9.0, 19.0)
	# reverse with the automatic
	_input(0, 1, 0)
	await _wait(5.0)
	_check("brake held: reverses, km/h", -bus.forward_speed * 3.6, 4.0, 25.0)
	# hold and start on the steepest road there is
	var tilt := Basis(Vector3.RIGHT, atan(0.14))
	ground.transform = Transform3D(tilt, tilt * Vector3(0, -5, 0))
	bus.reset_to(Transform3D(tilt, Vector3.ZERO))
	_input(0, 0, 0)
	await _wait(2.0)
	p = bus.position
	await _wait(4.0)
	_check("14 % slope, no pedals: creep mm", bus.position.distance_to(p) * 1000.0, 0.0, 5.0)
	var least := 0.0
	bus.throttle = 1.0
	for i in 120 * 8:
		await _tick()
		least = minf(least, bus.forward_speed)
	_check("14 % slope: rolls back at most m/s", -least, 0.0, 0.2)
	_check("14 % slope: km/h after 8 s", bus.speed * 3.6, 15.0, 45.0)
	bus.queue_free()
	ground.queue_free()
	await physics_frame


func _world(id: String) -> void:
	var w := Worlds.make(Worlds.find(id))
	root.add_child(w)
	await w.build()
	if w.has_method("focus_at"):
		w.focus_at(w.spawn_transform().origin)
	_new_bus()
	var open: bool = w.has_method("is_open")
	# --- the main route, a stretch at a time from several places so that hills, bends and junctions all come up
	var L: float = w.track_length
	for k in 4:
		await _stretch(w, id, L * (0.02 + k * 0.25), minf(L * 0.24, 900.0))
	if open:
		await _junctions(w)
		for pl: Dictionary in w.places():
			bus.reset_to(pl.transform)
			w.focus_at((pl.transform as Transform3D).origin)
			_input(0, 0, 0)
			hits.clear()
			await _wait(1.5)
			var off: float = bus.position.distance_to((pl.transform as Transform3D).origin)
			_check("place %s: stands there, m off" % pl.name, off, 0.0, 0.6)
			_check("  upright", bus.global_basis.y.y, 0.93, 1.0)
			_check("  nothing hit", hits.size(), 0, 0)
	bus.queue_free()
	root.remove_child(w)
	w.queue_free()
	await physics_frame
	await physics_frame


## Follows the route at a speed set by its bends, like a sensible bus driver.
func _stretch(w: Node3D, id: String, from: float, metres: float) -> void:
	var start: Transform3D = w.respawn_transform(from)
	if w.has_method("focus_at"):
		w.focus_at(start.origin)
	bus.reset_to(start)
	hits.clear()
	var s := from
	var done := 0.0
	var ticks := 0
	var roll := 0.0
	var light := 1e9
	var out := 0.0
	var climb := 0.0
	var fastest := 0.0
	var tail := 0.0
	while done < metres and ticks < 120 * 150:
		var tp: Dictionary = w.track_position(bus.global_position, s)
		done += wrapf(float(tp.s) - s, -w.track_length * 0.5, w.track_length * 0.5)
		s = tp.s
		var half: float = tp.width * 0.5
		out = maxf(out, absf(tp.lateral) + 1.25 - half)
		var here := _curve(w, s)
		if absf(here) < 0.004 and ticks > 240: # what a vehicle rolls in a bend includes the banking of the road
			tail = maxf(tail, absf(rad_to_deg(asin(bus.global_basis.x.y))))
		var v := 25.0
		for k in 12:
			var d := 3.0 + k * k * 0.9
			v = minf(v, sqrt(2.6 / maxf(absf(_curve(w, s + d)), 1e-4) + 2.0 * 2.2 * d))
		_hold(v)
		var look: float = 7.0 + bus.speed * 0.55
		var aim: Vector3 = bus.global_transform.affine_inverse() * (w.respawn_transform(s + look) as Transform3D).origin
		var bend := 2.0 * aim.x / maxf(aim.length_squared(), 1.0)
		var lim: float = minf(bus.spec.steer_max, bus.spec.wheelbase * bus.spec.steer_lat / maxf(bus.speed * bus.speed, 1.0) + bus.spec.steer_grip_angle)
		bus.steer = clampf(atan(bend * bus.spec.wheelbase) / lim, -1.0, 1.0)
		await _tick()
		ticks += 1
		if ticks > 120:
			roll = maxf(roll, absf(rad_to_deg(bus.global_basis.get_euler().z)))
			for q: RefCounted in bus.wheels:
				light = minf(light, q.load)
		climb = maxf(climb, absf(bus.global_basis.z.y))
		fastest = maxf(fastest, bus.speed)
	print("  %s from %.0f m: %.0f m in %.0f s, top %.0f km/h, steepest %.0f %%, roll %.1f deg (%.1f on straights), lightest wheel %.0f N, over the edge %.2f m, hits %s" % [id, from, done, ticks * DT, fastest * 3.6, climb * 100.0, roll, tail, light, maxf(out, 0.0), hits])
	_check("  got there", done / metres, 0.99, 2.0)
	_check("  roll, banking included, deg", roll, 0.0, 14.0)
	_check("  half the width over the edge of the road m", out, -9.0, 1.5)
	_check("  hits", hits.size(), 0, 0)


func _curve(w: Node3D, s: float) -> float:
	var p: Vector3 = w.respawn_transform(s - 6.0).origin
	var q: Vector3 = w.respawn_transform(s).origin
	var r: Vector3 = w.respawn_transform(s + 6.0).origin
	return Vector2(q.x - p.x, q.z - p.z).angle_to(Vector2(r.x - q.x, r.z - q.z)) / 6.0


## Turns off the route: at junctions, takes another road than the one it came on, at low speed.
func _junctions(w: Node3D) -> void:
	var lines: Array = w.map_lines()
	var ends := {}
	for l: PackedVector2Array in lines:
		if l.size() < 6:
			continue
		for back: bool in [false, true]:
			var pts := l.duplicate()
			if back:
				pts.reverse()
			var key := Vector2i((pts[0] / 6.0).round())
			if not ends.has(key):
				ends[key] = []
			(ends[key] as Array).append(pts)
	var tried := 0
	var good := 0
	var bad := ""
	for key: Vector2i in ends:
		var arms: Array = ends[key]
		if arms.size() < 3 or tried >= 8:
			continue
		var a: PackedVector2Array = arms[0]
		# the sharpest turn on offer
		var b: PackedVector2Array = arms[1]
		var da := (_along(a, 30.0) - a[0]).normalized()
		for c: PackedVector2Array in arms.slice(1):
			if absf(da.dot((_along(c, 30.0) - c[0]).normalized())) < absf(da.dot((_along(b, 30.0) - b[0]).normalized())):
				b = c
		tried += 1
		if await _turn(w, a, b):
			good += 1
		else:
			bad += " (%d,%d)" % [a[0].x, a[0].y]
	_check("junctions taken onto another road, of %d%s" % [tried, bad], good, maxi(tried - 1, 0), tried)


func _along(p: PackedVector2Array, d: float) -> Vector2:
	for i in range(1, p.size()):
		var seg := p[i].distance_to(p[i - 1])
		if d <= seg:
			return p[i - 1].lerp(p[i], d / maxf(seg, 0.001))
		d -= seg
	return p[p.size() - 1]


func _turn(w: Node3D, a: PackedVector2Array, b: PackedVector2Array) -> bool:
	var at := _along(a, 34.0)
	var y: float = w.terrain_height(Vector3(at.x, 0, at.y))
	var to := (a[0] - at).normalized()
	var x: Transform3D = w.road_transform(Vector3(at.x, y, at.y), Vector3(to.x, 0, to.y))
	w.focus_at(x.origin)
	bus.reset_to(x)
	_input(0, 0, 0)
	hits.clear()
	var u := -34.0 # metres past the junction along b, negative before it
	var least := 1.0
	for i in 120 * 40:
		var p := Vector2(bus.global_position.x, bus.global_position.z)
		while u < 50.0 and p.distance_to(_route(a, b, u)) < 8.5:
			u += 0.5
		if u >= 44.0:
			var r: Dictionary = w.nearest_road(bus.global_position)
			var ok: bool = hits.is_empty() and least > 0.9 and r.dist < 4.0
			if not ok:
				print("    turn: hits %s, least upright %.2f, %.1f m from the road" % [hits, least, r.dist])
			return ok
		var g := _route(a, b, u)
		var aim: Vector3 = bus.global_transform.affine_inverse() * Vector3(g.x, bus.global_position.y, g.y)
		bus.steer = clampf(atan(2.0 * aim.x / maxf(aim.x * aim.x + aim.z * aim.z, 1.0) * bus.spec.wheelbase) / bus.spec.steer_max, -1.0, 1.0)
		_hold(4.5)
		await _tick()
		least = minf(least, bus.global_basis.y.y)
	print("    turn: did not get through, stopped at %.0f m, hits %s" % [u, hits])
	return false


func _route(a: PackedVector2Array, b: PackedVector2Array, u: float) -> Vector2:
	return _along(a, -u) if u < 0.0 else _along(b, u)
