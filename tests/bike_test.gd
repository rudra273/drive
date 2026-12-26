extends SceneTree
## Headless motorcycle test.
## HEAVY_MAX=300 tools/heavy.sh godot --headless --fixed-fps 120 --script res://tests/bike_test.gd [-- case case ... world=country]
## Cases: see CASES. No argument runs them all. Exit code 1 when an assertion fails.

const CASES: PackedStringArray = ["rest", "signs", "launch", "launch_notc", "brake", "topspeed", "corners", "lowspeed", "response", "slalom",
	"slope", "camber", "autodir", "manual", "locked", "nitro", "handbrake", "loose", "transition", "kerb", "seams", "drop", "graze", "fall", "symmetry", "soak", "perf", "world", "casual"]
const DT := 1.0 / 120.0
const Moto := preload("res://vehicle/bike.gd") # by path: works before the project was ever imported
const SURF := ["asphalt", "kerb", "gravel", "grass", "sand"]

var bike: Moto
var ground: StaticBody3D
var fails := 0
var shifts: Array[int] = []
var hits: Array[float] = []
var falls := 0
var soft := 0 ## falls that no hard hit explains
var world_id := "country"
var trace := false
var log: PackedStringArray = [] ## the last moments, printed after a fall when tracing


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var want: Array[String] = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("world="):
			world_id = a.trim_prefix("world=")
		elif a == "trace":
			trace = true
		else:
			want.append(a)
	for c in CASES:
		if want.is_empty() or c in want:
			await _setup()
			print("--- ", c)
			await call("_t_" + c)
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _setup() -> void:
	if bike != null:
		bike.queue_free()
		ground.queue_free()
		await physics_frame
	ground = _box(Vector3(0, -5, 0), Vector3(12000, 10, 12000), 0)
	root.add_child(ground)
	bike = (load("res://vehicle/bike.tscn") as PackedScene).instantiate()
	root.add_child(bike)
	shifts.clear()
	hits.clear()
	falls = 0
	bike.gear_changed.connect(func(g: int) -> void: shifts.append(g))
	bike.impact.connect(func(s: float, _p: Vector3) -> void: hits.append(s))
	bike.fell.connect(_fell)
	await _place(Transform3D.IDENTITY)


func _fell() -> void:
	falls += 1
	soft += 1 if bike._hit < bike.spec.fall_impact else 0
	if trace:
		print("\n".join(log))
	print("  (fell at %.0f km/h: lean %.0f deg, nose %.0f deg, sliding %.0f deg, hit %.1f m/s, surfaces %d %d)" % [bike.speed * 3.6, rad_to_deg(bike.lean),
		rad_to_deg(asin(-bike.global_basis.z.y)), _beta(), bike._hit, bike.wheels[0].surface, bike.wheels[1].surface])


func _box(pos: Vector3, size: Vector3, surface: int) -> StaticBody3D:
	var s := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	s.add_child(c)
	s.position = pos
	s.set_meta("surface", surface)
	return s


func _place(t: Transform3D) -> void:
	_input(0, 0, 0)
	bike.reset_to(t)
	await _wait(1.0)


func _input(t: float, b: float, s: float, h := 0.0) -> void:
	bike.throttle = t
	bike.brake = b
	bike.steer = s
	bike.handbrake = h


func _tick() -> void:
	await physics_frame
	if trace and Engine.get_physics_frames() % 4 == 0:
		log.append("      lean %.0f v %.0f hit %.1f touch %d wheels %s%s load %.0f %.0f surf %d %d n %.2f roll %.1f slide %.0f y %.2f" % [rad_to_deg(bike.lean), bike.speed * 3.6, bike._hit, bike._state.get_contact_count() if bike._state else 0, "F" if bike.wheels[0].grounded else "-", "R" if bike.wheels[1].grounded else "-",
			bike.wheels[0].load, bike.wheels[1].load, bike.wheels[0].surface, bike.wheels[1].surface, bike.wheels[1].normal.y, bike.angular_velocity.dot(-bike.global_basis.z), _beta(), bike.position.y])
		if log.size() > 14:
			log.remove_at(0)
	if not (bike.linear_velocity.is_finite() and bike.position.is_finite() and is_finite(bike.rpm)
			and bike.angular_velocity.is_finite() and is_finite(bike.wheels[0].omega) and is_finite(bike.lean)):
		print("  FAIL NaN/inf in bike state")
		quit(1)
		await create_timer(9.0).timeout


func _wait(sec: float) -> void:
	for i in int(sec / DT):
		await _tick()


## Starts already rolling: velocity and wheel speeds set, highest sensible gear chosen.
func _roll(kmh: float) -> void:
	await _place(Transform3D.IDENTITY)
	await _push(kmh / 3.6)


func _push(v: float) -> void:
	bike.linear_velocity = -bike.global_transform.basis.z * v
	for i in 2:
		bike._om[i] = v / bike._rad[i]
	var g := 1
	while g < 6 and v / bike._rad[1] * bike.spec.gears[g - 1] * bike.spec.final_drive * 9.549 > 8500.0:
		g += 1
	bike._set_gear(g)
	for i in 60:
		_hold(v)
		await _tick()


func _hold(v: float) -> void:
	bike.throttle = clampf((v - bike.forward_speed) * 0.5 + 0.10, 0.0, 1.0)


func _check(what: String, value: float, lo: float, hi: float) -> void:
	var ok := value >= lo and value <= hi
	if not ok:
		fails += 1
	print("  %s %-52s %9.3f  [%s .. %s]" % ["ok  " if ok else "FAIL", what, value, lo, hi])


func _true(what: String, ok: bool) -> void:
	if not ok:
		fails += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", what])


## Real sideways angle of travel, deg, + = sliding right.
func _beta() -> float:
	var f := -bike.global_basis.z
	var v := bike.linear_velocity
	return rad_to_deg(Vector2(f.x, f.z).angle_to(Vector2(v.x, v.z)))


func _yaw_right() -> float:
	return -bike.angular_velocity.y


## Level sideways acceleration in g from the curve ridden, + = right.
func _lat_g() -> float:
	return _yaw_right() * bike.speed / 9.81


func _t_rest() -> void:
	var y := bike.position.y
	var peak := 0.0
	for i in 240:
		await _tick()
		peak = maxf(peak, bike.linear_velocity.length() + bike.angular_velocity.length())
	_check("ride height offset m", y, -0.02, 0.02)
	_check("residual motion m/s + rad/s", peak, 0.0, 0.003)
	_check("lean deg", rad_to_deg(bike.lean), -0.05, 0.05)
	_check("total wheel load N", bike.wheels[0].load + bike.wheels[1].load, 275 * 9.7, 275 * 9.9)
	_check("idle rpm", bike.rpm, 1100, 1300)
	_check("two wheels", bike.wheels.size(), 2, 2)


func _t_signs() -> void:
	await _roll(50)
	bike.steer = 0.5
	for i in 120:
		_hold(50 / 3.6)
		await _tick()
	_true("steer +1 moves the bike to +X", bike.position.x > 0.3)
	_true("steer +1 yaws right", _yaw_right() > 0.1)
	_true("lean telemetry + and body leans right", bike.lean > 0.1 and bike.global_basis.y.x > 0.1)
	_true("steer_angle positive, only the front wheel steers", bike.steer_angle > 0.0 and bike.wheels[1].steer == 0.0)
	_true("omega positive rolling forward", bike.wheels[0].omega > 5)
	_true("contact patches move towards the lean", (bike.wheels[1].contact - bike.global_position).dot(bike.global_basis.x) > 0.01)


func _launch(label: String, to := 100.0) -> float:
	_input(1, 0, 0)
	var t := 0.0
	var t50 := 0.0
	var peak := 0.0
	var slip := 0.0
	var lift := 0.0
	while bike.speed < to / 3.6 and t < 15.0:
		await _tick()
		t += DT
		peak = maxf(peak, -bike.accel_g.z)
		slip = maxf(slip, bike.wheels[1].slip_ratio)
		lift = maxf(lift, bike.wheelie)
		if t50 == 0.0 and bike.speed > 50 / 3.6:
			t50 = t
	print("  %s 0-50 %.2f s, 0-%.0f %.2f s, peak %.2f g, peak slip %.2f, wheelie %.1f deg, gear %d, drift x %.3f m" % [label, t50, to, t, peak, slip, rad_to_deg(lift), bike.gear, bike.position.x])
	_true("did not fall", falls == 0)
	return t


func _t_launch() -> void:
	var lift := [0.0]
	var t := await _launch("TC on ")
	_check("0-100 km/h s", t, 3.0, 4.2)
	_check("straight-line drift m", absf(bike.position.x), 0.0, 0.05)
	while bike.speed < 200 / 3.6 and t < 40.0:
		await _tick()
		t += DT
	_check("0-200 km/h s", t, 9.0, 14.5)
	print("  shifts ", shifts)
	await _place(Transform3D.IDENTITY)
	_input(1, 0, 0)
	for i in 600:
		await _tick()
		lift[0] = maxf(lift[0], bike.wheelie)
	_check("assists on: highest wheelie deg", rad_to_deg(lift[0]), 0, 10)


func _t_launch_notc() -> void:
	bike.tc_on = false
	bike.esc_on = false
	var t := await _launch("TC off")
	_check("0-100 km/h s, TC off", t, 3.0, 5.0)
	# a deliberate wheelie: first gear, throttle opened at 30 km/h with nitro
	await _roll(30)
	bike.auto_gears = false
	_input(1, 0, 0)
	bike.nitro = true
	var top := 0.0
	for i in 480:
		await _tick()
		top = maxf(top, bike.wheelie)
	print("  wheelie with TC off and nitro: %.1f deg, %.0f km/h" % [rad_to_deg(top), bike.speed * 3.6])
	_check("TC off: full throttle never loops it, deg", rad_to_deg(top), 0, 60)
	_true("no fall", falls == 0)


func _stop() -> Array[float]:
	while bike.speed > 100.0 / 3.6:
		await _tick()
	var p := bike.position
	var t := 0.0
	var lock := 0.0
	var act := false
	var lift := 0.0
	while bike.speed > 0.1 and t < 9.0:
		await _tick()
		t += DT
		act = act or bike.abs_active
		lock = minf(lock, minf(bike.wheels[0].slip_ratio, bike.wheels[1].slip_ratio))
		lift = minf(lift, bike.wheelie)
	return [bike.position.distance_to(p), t, lock, 1.0 if act else 0.0, absf(rad_to_deg(bike.rotation.y)), rad_to_deg(lift)]


func _t_brake() -> void:
	await _roll(104)
	_input(0, 1, 0)
	var a := await _stop()
	print("  ABS on : %.1f m, %.2f s, mean %.2f g, rear lift %.1f deg, yaw %.1f deg" % [a[0], a[1], 27.78 * 27.78 / 2.0 / a[0] / 9.81, a[5], a[4]])
	_check("100-0 km/h m, ABS on", a[0], 36, 45)
	_true("abs_active was reported", a[3] > 0.5)
	_check("rear wheel lift deg, ABS on", a[5], -6, 0)
	bike.abs_on = false
	await _roll(104)
	_input(0, 1, 0)
	var b := await _stop()
	print("  ABS off: %.1f m, %.2f s, worst slip %.2f, rear lift %.1f deg, yaw %.1f deg" % [b[0], b[1], b[2], b[5], b[4]])
	_check("100-0 km/h m, ABS off", b[0], 36, 60)
	_true("a wheel locks without ABS", b[2] < -0.95)
	_check("rear wheel lift deg, ABS off", b[5], -40, 0)
	_true("still upright", falls == 0)
	bike.abs_on = true
	await _roll(100)
	bike.steer = 0.7
	for i in 150:
		_hold(100 / 3.6)
		await _tick()
	var h := bike.rotation.y
	_input(0, 1, 0.7)
	await _wait(1.0)
	_check("full brake in a curve: more heading change deg", rad_to_deg(angle_difference(bike.rotation.y, h)), 8, 60)
	await _wait(3.0)
	_true("stops upright", falls == 0 and bike.speed < 0.6 or bike.gear < 0)


func _t_topspeed() -> void:
	await _roll(200)
	_input(1, 0, 0)
	var last := 0.0
	for i in 60:
		await _wait(1.0)
		if bike.speed - last < 0.01 and i > 5:
			break
		last = bike.speed
	print("  gear %d, %.0f rpm" % [bike.gear, bike.rpm])
	_check("top speed km/h", bike.speed * 3.6, 230, 275)
	_check("weave: yaw rate deg/s", absf(rad_to_deg(_yaw_right())), 0, 0.1)


## Held steering input at a held speed: lean, curve and jitter.
func _t_corners() -> void:
	for kmh: float in [30.0, 60.0, 90.0, 130.0, 180.0]:
		for s: float in [0.5, 1.0]:
			await _roll(kmh)
			bike.steer = s
			for i in 360:
				_hold(kmh / 3.6)
				await _tick()
			var lo := 9.0
			var hi := -9.0
			var g := 0.0
			var rho := 0.0
			for i in 120:
				_hold(kmh / 3.6)
				await _tick()
				lo = minf(lo, bike.lean)
				hi = maxf(hi, bike.lean)
				g += _lat_g() / 120.0
				rho = maxf(rho, bike._rho[0])
			var mean := (lo + hi) * 0.5
			print("  %3.0f km/h (%3.0f), steer %.1f: lean %.1f deg, %.2f g, radius %.0f m, body slip %.1f deg, front tyre use %.2f, slip F %.1f R %.1f deg, steer %.1f deg" % [
				kmh, bike.speed * 3.6, s, rad_to_deg(mean), g, bike.speed * bike.speed / maxf(g * 9.81, 0.01), _beta(), rho,
				rad_to_deg(bike.wheels[0].slip_angle), rad_to_deg(bike.wheels[1].slip_angle), rad_to_deg(bike.steer_angle)])
			_check("%.0f km/h: lean against tan(lean) = g, deg off" % kmh, rad_to_deg(absf(mean - atan(g))), 0, 2.5)
			_check("%.0f km/h: lean wobble deg" % kmh, rad_to_deg(hi - lo), 0, 0.6)
			if s == 1.0 and kmh >= 60.0:
				_check("%.0f km/h: full lean deg" % kmh, rad_to_deg(mean), 42, 50)
	_true("never fell", falls == 0)
	_check("nothing touched the ground", hits.size(), 0, 0)


func _t_lowspeed() -> void:
	await _roll(8)
	bike.steer = 1.0
	var x0 := 1e9
	var x1 := -1e9
	for i in 1200:
		_hold(8 / 3.6)
		await _tick()
		x0 = minf(x0, bike.position.x)
		x1 = maxf(x1, bike.position.x)
	_check("U-turn width at 8 km/h m", x1 - x0, 4, 8)
	_check("lean at 8 km/h deg", rad_to_deg(bike.lean), 0, 20)


func _t_response() -> void:
	for kmh: float in [50.0, 100.0, 200.0]:
		await _roll(kmh)
		bike.steer = 1.0
		var t := 0.0
		var t30 := 0.0
		var top := 0.0
		while t < 3.0:
			_hold(kmh / 3.6)
			await _tick()
			t += DT
			top = maxf(top, bike.lean)
			if t30 == 0.0 and bike.lean > deg_to_rad(30.0):
				t30 = t
		var full := bike.lean
		bike.steer = 0.0
		t = 0.0
		var under := 0.0
		var up := 0.0
		while t < 3.0:
			_hold(kmh / 3.6)
			await _tick()
			t += DT
			under = minf(under, bike.lean)
			if up == 0.0 and bike.lean < deg_to_rad(5.0):
				up = t
		print("  %.0f km/h: 30 deg after %.2f s, full %.1f deg, back under 5 deg after %.2f s" % [kmh, t30, rad_to_deg(full), up])
		_check("time to 30 deg s", t30, 0.35, 0.9)
		_check("lean overshoot deg", rad_to_deg(top - full), 0, 1.5)
		_check("overshoot past upright deg", rad_to_deg(-under), 0, 1.5)
		_check("runs straight again: yaw deg/s", absf(rad_to_deg(_yaw_right())), 0, 0.2)


func _t_slalom() -> void:
	for kmh: float in [60.0, 110.0, 180.0]:
		await _roll(kmh)
		var slip := 0.0
		var rate := 0.0
		var hi := 0.0
		var lo := 0.0
		for i in 960:
			bike.steer = 1.0 if (i / 120) % 2 == 0 else -1.0
			_hold(kmh / 3.6)
			var was := bike.lean
			await _tick()
			slip = maxf(slip, absf(_beta()))
			rate = maxf(rate, absf(bike.lean - was) / DT)
			hi = maxf(hi, bike.lean)
			lo = minf(lo, bike.lean)
		print("  %.0f km/h full flicks each second: lean %.0f .. %.0f deg, roll rate %.0f deg/s, still at %.0f km/h" % [kmh, rad_to_deg(lo), rad_to_deg(hi), rad_to_deg(rate), bike.speed * 3.6])
		_check("peak body slip deg", slip, 0, 8)
		_check("lean stays inside deg", rad_to_deg(maxf(hi, -lo)), 20, 52)
	_true("never fell", falls == 0)


func _tilt(a: float, h: float) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, a) * Basis(Vector3.UP, h), Vector3.ZERO)


func _t_slope() -> void:
	var a := atan(0.12)
	ground.transform = Transform3D(Basis(Vector3.RIGHT, a), Basis(Vector3.RIGHT, a) * Vector3(0, -5, 0))
	for held: bool in [true, false]:
		bike.spec.auto_hold = not held
		bike.auto_gears = false
		for h: float in [0.0, PI, PI / 2, -PI / 2, 0.7]:
			bike.reset_to(_tilt(a, h))
			_input(0, 1 if held else 0, 0)
			await _wait(2.0)
			var p := bike.position
			var peak := 0.0
			for i in 1200:
				await _tick()
				peak = maxf(peak, bike.linear_velocity.length())
			var tag := "%s, heading %3.0f: " % ["braked" if held else "no hands", rad_to_deg(h)]
			_check(tag + "creep in 10 s mm", bike.position.distance_to(p) * 1000.0, 0, 2)
			_check(tag + "peak speed mm/s", peak * 1000.0, 0, 3)
			_check(tag + "stands plumb, lean deg", rad_to_deg(bike.lean), -0.3, 0.3)
	bike.auto_gears = true
	bike.reset_to(_tilt(a, 0.0 if (_tilt(a, 0.0).basis.z).y < 0 else PI)) # facing uphill
	_input(0, 0.15, 0)
	await _wait(1.0)
	var y := bike.position.y
	_input(0.5, 0, 0)
	await _wait(3.0)
	_true("hill start climbs", bike.position.y > y + 0.5)
	_check("hill start 50 % throttle, km/h after 3 s", bike.speed * 3.6, 20, 90)
	_true("never fell", falls == 0)


## Riding along a road that is tilted sideways.
func _t_camber() -> void:
	var a := atan(0.08)
	ground.transform = Transform3D(Basis(Vector3.BACK, a), Basis(Vector3.BACK, a) * Vector3(0, -5, 0))
	bike.reset_to(Transform3D.IDENTITY)
	await _wait(1.0)
	await _push(80 / 3.6)
	for i in 480:
		_hold(80 / 3.6)
		await _tick()
	_check("8 % cross slope at 80 km/h: lean deg", rad_to_deg(bike.lean), -0.5, 0.5)
	_check("sideways drift in 4 s, m", absf(bike.position.x), 0, 1.5)


func _t_autodir() -> void:
	await _roll(40)
	_input(0, 1, 0)
	await _wait(1.6)
	_check("stopped, km/h", bike.speed * 3.6, 0, 6)
	await _wait(2.5)
	_check("pushing back: gear", bike.gear, -1, -1)
	_check("pushing back km/h", -bike.forward_speed * 3.6, 3, 8)
	_input(1, 0, 0)
	await _wait(3.0)
	_true("throttle rides forward again", bike.gear >= 1 and bike.forward_speed > 3)
	print("  gears: ", shifts)
	_true("never fell", falls == 0)


func _t_manual() -> void:
	bike.auto_gears = false
	_input(1, 0, 0)
	await _wait(6.0)
	_check("stays in 1st on the limiter", bike.gear, 1, 1)
	_true("on_limiter reported", bike.on_limiter)
	_check("limiter holds rpm", bike.rpm, 9300, 10000)
	bike.shift_up()
	await _wait(0.6)
	_check("2nd: rpm dropped", bike.rpm, 6500, 9300)
	bike.shift_down()
	_check("over-rev downshift refused", bike.gear, 2, 2)
	_input(0, 1, 0)
	await _wait(5.0)
	_check("standing with idle, no stall", bike.rpm, 1100, 1400)
	bike.auto_gears = true
	await _roll(100)
	for i in 600:
		_hold(100 / 3.6)
		await _tick()
	var steady := bike.gear
	shifts.clear()
	for i in 1200:
		_hold(100 / 3.6)
		await _tick()
	_check("cruise 100: gear changes in 10 s", shifts.size(), 0, 1)
	bike.throttle = 1.0
	await _wait(1.0)
	print("  cruise gear %d -> kickdown gear %d, %.0f rpm" % [steady, bike.gear, bike.rpm])
	_true("kickdown", bike.gear < steady)
	_check("kickdown lands in the strong rev range, rpm", bike.rpm, 6500, 9800)


func _t_locked() -> void:
	bike.controls_locked = true
	_input(1, 0, 0.5)
	var p := bike.position
	await _wait(3.0)
	_check("locked: moved mm", bike.position.distance_to(p) * 1000, 0, 3)
	_true("locked: engine revs", bike.rpm > 5000)
	bike.controls_locked = false
	_input(1, 0, 0)
	await _wait(2.0)
	_check("released: km/h after 2 s", bike.speed * 3.6, 45, 80)


func _t_nitro() -> void:
	await _roll(100)
	_input(1, 0, 0)
	await _wait(3.0)
	var plain := bike.speed
	await _roll(100)
	_input(1, 0, 0)
	bike.nitro = true
	await _tick()
	await _tick()
	_true("lights", bike.nitro_active)
	await _wait(3.0)
	_check("nitro gains km/h in 3 s from 100", (bike.speed - plain) * 3.6, 10, 45)
	await _wait(1.0)
	_true("runs dry and goes out", not bike.nitro_active and bike.nitro_level < 0.02)
	bike.nitro_enabled = false
	_true("no fall", falls == 0)


## Rear brake lever only, in a curve, at 80 km/h.
func _t_handbrake() -> void:
	await _roll(80)
	bike.steer = 0.4
	await _wait(0.8)
	_input(0, 0, 0.4, 1)
	var b := 0.0
	for i in 180:
		await _tick()
		b = maxf(b, absf(_beta()))
	_input(0, 0, 0)
	await _wait(2.0)
	print("  rear brake slide: %.1f deg, %.0f km/h left" % [b, bike.speed * 3.6])
	_check("assists on: slide deg", b, 0, 30)
	_check("straight again deg", absf(_beta()), 0, 2)
	_true("no fall", falls == 0)


func _t_loose() -> void:
	for sf: int in [2, 3, 4]:
		ground.set_meta("surface", sf)
		await _roll(60)
		_true("%s: surface read" % SURF[sf], bike.wheels[0].surface == sf)
		var slip := 0.0
		var hi := 0.0
		var air := 0
		for i in 960:
			bike.steer = 1.0 if (i / 160) % 2 == 0 else -1.0
			_hold(60 / 3.6)
			await _tick()
			slip = maxf(slip, absf(_beta()))
			hi = maxf(hi, absf(bike.lean))
			air += 0 if bike.wheels[0].grounded and bike.wheels[1].grounded else 1
		print("  %s: full flicks at 60 km/h: lean %.0f deg, body slip %.0f deg, ticks with a wheel up %d" % [SURF[sf], rad_to_deg(hi), slip, air])
		_check("body slip deg", slip, 0, 20)
		await _roll(80)
		_input(0, 1, 0)
		var p := bike.position
		var t := 0.0
		while bike.speed > 0.3 and t < 12:
			await _tick()
			t += DT
		_check("80-0 km/h m", bike.position.distance_to(p), 30, 80)
		await _place(Transform3D.IDENTITY)
		_input(1, 0, 0)
		await _wait(3.0)
		_check("full throttle 3 s km/h", bike.speed * 3.6, 25, 75)
	_true("never fell", falls == 0)
	ground.set_meta("surface", 0)


## Leaving the asphalt while leaned over.
func _t_transition() -> void:
	for sf: int in [2, 3, 4]:
		var g := _box(Vector3(52, -0.03, 0), Vector3(100, 0.08, 2000), sf) # starts at x = 2, 1 cm up
		root.add_child(g)
		await _roll(80)
		var worst := 0.0
		var slip := 0.0
		bike.steer = 1.0
		for i in 480:
			_hold(60 / 3.6 if bike.position.x > 2.0 else 80 / 3.6)
			await _tick()
			worst = maxf(worst, absf(bike.lean))
			slip = maxf(slip, absf(_beta()))
		print("  onto %s at full lean, 80 km/h: slip %.1f deg, lean now %.0f deg" % [SURF[sf], slip, rad_to_deg(bike.lean)])
		_check("max lean deg", rad_to_deg(worst), 30, 52)
		_check("body slip deg", slip, 0, 25)
		_true("no fall", falls == 0)
		g.queue_free()


func _t_kerb() -> void:
	for q: Array in [[0.06, 100.0, 0.0], [0.12, 50.0, 0.0], [0.15, 30.0, 0.0], [0.06, 80.0, 0.12], [0.12, 40.0, 0.25], [0.12, 20.0, 0.5]]:
		var h: float = q[0]
		var k := _box(Vector3(0, h * 0.5 - 0.005, -200), Vector3(400, h, 360), 1) # begins at z = -20
		root.add_child(k)
		hits.clear()
		falls = 0
		await _place(Transform3D(Basis(Vector3.UP, -float(q[2])), Vector3.ZERO))
		await _push(float(q[1]) / 3.6)
		var nose := 0.0
		var tip := 0.0
		var up := 0.0
		for i in 480:
			_hold(float(q[1]) / 3.6)
			await _tick()
			nose = maxf(nose, absf(rad_to_deg(asin(-bike.global_basis.z.y))))
			tip = maxf(tip, absf(rad_to_deg(bike.lean)))
			up = maxf(up, bike.position.y - h)
		print("  %.0f cm step at %.0f km/h, %.0f deg from square: pitch %.1f deg, lean %.1f deg, jump %.2f m, body hits %s, now %.0f km/h" % [
			h * 100.0, q[1], rad_to_deg(q[2]), nose, tip, up, hits.slice(0, 3), bike.speed * 3.6])
		_true("rides up", bike.position.y > h - 0.05 and bike.speed * 3.6 > float(q[1]) * 0.8)
		_check("pitch deg", nose, 0, 25)
		_check("lean deg", tip, 0, 12)
		_true("no fall, no body contact", falls == 0 and hits.is_empty())
		k.queue_free()
	# along a kerb with one side higher, and off again
	var e := _box(Vector3(5.0, 0.055, -150), Vector3(10, 0.12, 280), 1)
	root.add_child(e)
	await _place(Transform3D.IDENTITY)
	await _push(60 / 3.6)
	for i in 720:
		_hold(60 / 3.6)
		bike.steer = 0.12 if i < 240 else -0.16
		await _tick()
	_true("12 cm kerb at a shallow angle, up and down: no fall", falls == 0)
	e.queue_free()


func _t_seams() -> void:
	ground.position.y = -30
	var f := PackedVector3Array()
	for x in range(-3, 3):
		for z in range(-300, 10):
			var a := Vector3(x * 2.0, 0, z * 2.0)
			var b := a + Vector3(2, 0, 0)
			var c := a + Vector3(0, 0, 2)
			var d := a + Vector3(2, 0, 2)
			f.append_array([a, b, c, b, d, c])
	var body := _box(Vector3.ZERO, Vector3.ONE, 0)
	var tri := ConcavePolygonShape3D.new()
	tri.set_faces(f)
	(body.get_child(0) as CollisionShape3D).shape = tri
	root.add_child(body)
	await _place(Transform3D(Basis.IDENTITY, Vector3(0.5, 0, 0)))
	await _push(150 / 3.6)
	for i in 120: # let the squat of the start settle
		_hold(150 / 3.6)
		await _tick()
	var peak := 0.0
	var pitch := 0.0
	for i in 480:
		_hold(150 / 3.6)
		await _tick()
		peak = maxf(peak, absf(bike.linear_velocity.y))
		pitch = maxf(pitch, absf(bike._pitch_rate))
	_check("trimesh seams at 150: vertical speed m/s", peak, 0, 0.02)
	_check("trimesh seams at 150: pitch rate rad/s", pitch, 0, 0.03)
	body.queue_free()


func _t_drop() -> void:
	bike.reset_to(Transform3D(Basis.IDENTITY, Vector3(0, 1.0, 0)))
	await _wait(0.2)
	_true("airborne: wheels not grounded", not bike.wheels[0].grounded)
	await _wait(3.0)
	_check("1 m drop: settled height m", bike.position.y, -0.03, 0.03)
	_true("upright, no fall", falls == 0 and absf(bike.lean) < 0.01)
	# jump off a 0.8 m ledge at 70 km/h
	var k := _box(Vector3(0, 0.3, 40), Vector3(20, 1.0, 140), 0) # top at 0.8, ends at z = -30
	root.add_child(k)
	await _place(Transform3D(Basis.IDENTITY, Vector3(0, 0.8, 30)))
	await _push(70 / 3.6)
	var nose := 0.0
	for i in 480:
		_hold(70 / 3.6)
		await _tick()
		nose = maxf(nose, absf(rad_to_deg(asin(-bike.global_basis.z.y))))
	_check("0.8 m ledge at 70 km/h: pitch deg", nose, 0, 25)
	_true("lands upright and rides on", falls == 0 and bike.speed > 15)
	k.queue_free()


## Brushing a wall must not throw the rider off.
func _t_graze() -> void:
	var k := _box(Vector3(6, 1, -200), Vector3(1, 4, 600), 5) # face at x = 5.5
	root.add_child(k)
	for q: Array in [[60.0, 0.14], [100.0, 0.10]]:
		await _place(Transform3D(Basis(Vector3.UP, -float(q[1])), Vector3.ZERO))
		hits.clear()
		falls = 0
		await _push(float(q[0]) / 3.6)
		for i in 480:
			_hold(float(q[0]) / 3.6)
			await _tick()
		print("  wall at %.0f km/h, %.0f deg: hits %s, speed now %.0f km/h, lean %.0f deg" % [q[0], rad_to_deg(q[1]), hits.slice(0, 4), bike.speed * 3.6, rad_to_deg(bike.lean)])
		_true("touched the wall and stayed on", hits.size() > 0 and falls == 0)
		_true("stayed on this side", bike.position.x < 5.5)
	k.queue_free()


func _t_fall() -> void:
	var k := _box(Vector3(0, 1, -60), Vector3(60, 4, 1), 5)
	root.add_child(k)
	await _roll(70)
	await _wait(5.0)
	print("  impacts ", hits.slice(0, 5))
	_true("head-on at 70 km/h: fallen and signalled once", bike.fallen and falls == 1)
	_check("impact strength (hit at ~18 m/s)", hits.max() if hits.size() > 0 else 0.0, 5, 30)
	_true("did not pass the wall", bike.position.z > -60)
	_check("lies on its side: up.y", bike.global_basis.y.y, -0.5, 0.35)
	_check("comes to rest m/s", bike.speed, 0, 0.1)
	_check("not under the ground m", bike.to_global(bike.center_of_mass).y, 0.1, 0.6)
	_input(1, 0, 0)
	await _wait(1.0)
	_check("ignores the throttle m/s", bike.speed, 0, 0.1)
	k.queue_free()
	await _place(Transform3D(Basis(Vector3.UP, 1.0), Vector3(20, 0, 20)))
	_true("reset: not fallen", not bike.fallen)
	_check("reset: lean deg", rad_to_deg(bike.lean), -0.1, 0.1)
	_check("reset: speed m/s", bike.speed, 0, 0.01)
	_check("reset: moved m", bike.position.distance_to(Vector3(20, 0, 20)), 0, 0.02)
	_input(1, 0, 0)
	await _wait(2.0)
	_check("reset: rides off, km/h after 2 s", bike.speed * 3.6, 45, 80)
	# low speed bump: no fall
	k = _box(Vector3(0, 1, -30), Vector3(60, 4, 1), 5)
	root.add_child(k)
	falls = 0
	await _roll(12)
	await _wait(8.0)
	_true("wall at 12 km/h: stays up", falls == 0)
	k.queue_free()
	# knocked over at speed
	await _roll(90)
	bike.global_basis = bike.global_basis * Basis(Vector3.BACK, -1.3)
	await _wait(0.4)
	_true("extreme lean: fallen", bike.fallen)
	var p := bike.position
	await _wait(6.0)
	_check("slides to a stop, m", bike.position.distance_to(p), 20, 120)
	_check("at rest m/s", bike.speed, 0, 0.1)


func _t_symmetry() -> void:
	var end: Array[Vector3] = []
	var leans: Array[float] = []
	for sg: float in [1.0, -1.0]:
		await _roll(90)
		for i in 960:
			bike.steer = sg * (0.8 if i < 400 else -0.5)
			_hold(90 / 3.6)
			if i > 800:
				bike.throttle = 0.0
				bike.brake = 0.6
			await _tick()
			if i == 399:
				leans.append(bike.lean)
		end.append(bike.position)
		bike.brake = 0.0
	print("  right end %s, left end %s" % [end[0], end[1]])
	_check("mirrored end point off by m", Vector3(end[0].x + end[1].x, 0, end[0].z - end[1].z).length(), 0, 0.5)
	_check("mirrored lean off by deg", absf(rad_to_deg(leans[0] + leans[1])), 0, 0.2)


## Ten minutes' worth of random thumbs on mixed ground, assists on and off: nothing may blow up.
func _t_soak() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var top_w := 0.0
	for r in 12:
		ground.set_meta("surface", [0, 2, 3, 4][r % 4])
		bike.tc_on = r < 8
		bike.esc_on = r < 8
		bike.abs_on = r < 8
		if r == 8:
			_check("falls with assists on, 80 s of random riding", falls, 0, 0)
		await _roll(rng.randf_range(20, 120))
		var t := 0
		while t < 1200:
			_input(rng.randf(), rng.randf() if rng.randf() < 0.3 else 0.0, rng.randf_range(-1, 1), 1.0 if rng.randf() < 0.1 else 0.0)
			bike.nitro = rng.randf() < 0.2
			for i in 60:
				await _tick()
				top_w = maxf(top_w, bike.angular_velocity.length())
			t += 60
			if bike.fallen:
				bike.reset_to(Transform3D(bike.global_basis, Vector3(bike.position.x, 0, bike.position.z)))
	print("  falls in all: %d (the last 40 s are without assists)" % falls)
	_check("fastest rotation rad/s", top_w, 0, 12)
	bike.nitro = false
	ground.set_meta("surface", 0)


## Against the car in the same minute, so a busy Mac does not decide the result.
func _t_perf() -> void:
	await _roll(100)
	bike.steer = 0.2
	bike.throttle = 0.4
	var car: RigidBody3D = (load("res://vehicle/vehicle.tscn") as PackedScene).instantiate()
	root.add_child(car)
	car.call("reset_to", Transform3D(Basis.IDENTITY, Vector3(30, 0, 0)))
	await _wait(1.0)
	car.set("throttle", 0.4)
	car.set("steer", 0.2)
	bike.set_physics_process(false)
	car.set_physics_process(false)
	var best := [1e9, 1e9]
	for r in 10:
		for k in 2:
			var b: RigidBody3D = bike if k == 0 else car
			var t := Time.get_ticks_usec()
			for i in 300:
				b._physics_process(DT)
			best[k] = minf(best[k], (Time.get_ticks_usec() - t) / 300.0)
	bike.set_physics_process(true)
	print("  bike %.1f, car %.1f microseconds per tick" % best)
	_check("cost per tick, microseconds", best[0], 0, 250)
	_check("share of the car's cost", best[0] / best[1], 0, 1)
	car.queue_free()


# ------------------------------------------------------------------ real ground

## The main route of an open world, then off the road at every place in it.
func _t_world() -> void:
	ground.position.y = -500
	var w := WorldRegistry.create(world_id) as OpenWorld
	root.add_child(w)
	await w.build()
	await physics_frame
	falls = 0
	hits.clear()
	var x := w.respawn_transform(0.0)
	w.focus_at(x.origin)
	bike.reset_to(x)
	await _wait(0.5)
	var s := 0.0
	var done := 0.0
	var n := 0
	var air := 0
	var off := 0.0
	var top := 0.0
	var tilt := 0.0
	var jolt: Array[float] = []
	var roll: Array[float] = []
	var pv := bike.linear_velocity
	var pr := 0.0
	var stuck := 0
	var goal := minf(w.track_length, 6000.0)
	while done < goal and n < 120 * 400:
		await _tick()
		n += 1
		var p := bike.global_position
		var tp := w.track_position(p, s)
		done += wrapf(float(tp.s) - s, -w.track_length / 2.0, w.track_length / 2.0)
		s = tp.s
		var v := bike.speed
		top = maxf(top, v)
		off = maxf(off, absf(float(tp.lateral) - 1.6))
		if trace and n % 30 == 0:
			print("   s %.0f lat %.1f v %.0f lean %.0f steer %.2f plan? thr %.1f brk %.1f slide %.0f surf %d" % [s, tp.lateral, v * 3.6, rad_to_deg(bike.lean), bike.steer, bike.throttle, bike.brake, _beta(), bike.wheels[0].surface])
		tilt = maxf(tilt, absf(bike.lean))
		var plan := 45.0
		for k in 12:
			var d := 5.0 + k * k * 1.3
			var c := _curv(w, s + d)
			plan = minf(plan, sqrt(5.5 / maxf(c, 1e-4) + 2.0 * 4.5 * d))
		_input(clampf((plan - v) * 0.4, 0, 1), clampf((v - plan) * 0.25, 0, 1), 0)
		var l := bike.global_transform.affine_inverse() * (w.respawn_transform(s + 6.0 + v * 0.75) * Vector3(1.6, 0, 0))
		bike.steer = _aim(l, v)
		air += 0 if bike.wheels[0].grounded and bike.wheels[1].grounded else 1
		if n > 120:
			jolt.append(absf((bike.linear_velocity - pv).dot(bike.global_basis.y)) * 120.0 / 9.81)
			var lr := bike.angular_velocity.dot(bike.global_basis.z)
			roll.append(absf(lr - pr) * 120.0)
			pr = lr
		pv = bike.linear_velocity
		stuck = stuck + 1 if v < 0.5 and n > 600 else 0
		if stuck > 360 or bike.fallen:
			print("  stopped at s %.0f, fallen %s, %s" % [s, bike.fallen, p])
			break
	jolt.sort()
	roll.sort()
	print("  %s main route: %.0f m in %.0f s, top %.0f km/h, max lean %.0f deg, line error %.1f m, ticks with a wheel up %d of %d" % [
		world_id, done, n * DT, top * 3.6, rad_to_deg(tilt), off, air, n])
	print("  jolt along the bike: median %.3f g, 99 %% %.2f g, max %.2f g; roll acceleration: median %.2f, 99 %% %.1f, max %.1f rad/s2; body hits %s" % [
		jolt[jolt.size() / 2], jolt[int(jolt.size() * 0.99)], jolt[-1], roll[roll.size() / 2], roll[int(roll.size() * 0.99)], roll[-1], hits.slice(0, 5)])
	_check("route finished, share", done / goal, 1, 1.1)
	_check("falls on the road", falls, 0, 0)
	_check("line error m", off, 0, 4)
	_check("99 % of vertical jolts g", jolt[int(jolt.size() * 0.99)], 0, 1.8)
	# off the road
	falls = 0
	hits.clear()
	var lost := 0
	var alone := 0
	var dist := 0.0
	var nose := 0.0
	air = 0
	n = 0
	for q: Dictionary in w.places():
		w.focus_at(q.transform.origin)
		bike.reset_to(q.transform)
		await _wait(0.3)
		bike.linear_velocity = -bike.global_basis.z * 10.0
		var p0 := bike.global_position
		var f0 := falls
		for t in 960:
			_input(clampf((13.0 - bike.speed) * 0.3, 0, 0.8), 0, 0.3 if t < 300 else -0.35 if t < 600 else 0.2)
			await _tick()
			var c := bike.global_position
			dist += p0.distance_to(c)
			p0 = c
			n += 1
			nose = maxf(nose, absf(bike.global_basis.z.y))
			air += 0 if bike.wheels[0].grounded or bike.wheels[1].grounded else 1
			if c.y < w.terrain_height(c) - 0.6 and not w.in_tunnel(c):
				lost += 1
				break
			if bike.fallen:
				if hits.is_empty() or hits.max() < 1.5:
					alone += 1
				break
		print("  %-22s surfaces now %d/%d, %.0f km/h, %s %s" % [q.name, bike.wheels[0].surface, bike.wheels[1].surface, bike.speed * 3.6, "FELL" if falls > f0 else "up", hits.slice(0, 4)])
		hits.clear()
	print("  off the road: %d places, %.0f m, steepest %.0f deg, both wheels up %.1f %%, falls %d" % [w.places().size(), dist, rad_to_deg(asin(nose)), 100.0 * air / n, falls])
	_check("dropped through the ground", lost, 0, 0)
	_check("falls without hitting anything", alone, 0, 0)
	w.queue_free()
	await physics_frame


## A casual player on real roads: steering only fully left, fully right or not at all, as with the touch buttons, and full
## lock simply held. Falls must come from hitting something hard, never from the steering itself.
func _t_casual() -> void:
	ground.position.y = -500
	var w := WorldRegistry.create(world_id) as OpenWorld
	root.add_child(w)
	await w.build()
	await physics_frame
	await _place(w.respawn_transform(0.0))
	soft = 0
	# full lock held for 2 s, then the other way, on the throttle, off it, and braking
	for kmh: float in [60.0, 90.0, 120.0]:
		var down := 0
		var peak := 0.0
		var tries := 0
		for i in 12:
			for side: float in [-1.0, 1.0]:
				var x := w.respawn_transform(w.track_length * i / 12.0)
				w.focus_at(x.origin)
				bike.reset_to(x)
				await _wait(0.1)
				hits.clear()
				falls = 0
				tries += 1
				await _push(kmh / 3.6)
				for t in 480:
					var brk := 1.0 if i % 3 == 2 and t > 60 else 0.0
					_input(1.0 if i % 3 == 0 else 0.0, brk, side if t < 240 else -side)
					await _tick()
					peak = maxf(peak, absf(rad_to_deg(bike.lean)) if hits.is_empty() else 0.0)
					if bike.fallen:
						break
				if falls > 0:
					down += 1
		print("  %s, full lock held at %.0f km/h: %d of %d ended in a crash, lean up to %.0f deg before any hit" % [world_id, kmh, down, tries, peak])
	_check("full lock: falls without a hard hit", soft, 0, 0)
	# along the route with nothing but full left, full right and nothing
	for kmh: float in [60.0, 90.0, 120.0]:
		var x := w.respawn_transform(0.0)
		w.focus_at(x.origin)
		bike.reset_to(x)
		await _wait(0.3)
		falls = 0
		hits.clear()
		var s := 0.0
		var done := 0.0
		var n := 0
		var wide := 0
		while done < minf(w.track_length, 4000.0) and n < 120 * 300:
			await _tick()
			n += 1
			var tp := w.track_position(bike.global_position, s)
			done += wrapf(float(tp.s) - s, -w.track_length / 2.0, w.track_length / 2.0)
			s = tp.s
			var v := bike.speed
			wide += 1 if absf(tp.lateral) > float(tp.width) * 0.5 else 0
			# brakes late: looks only 2 s ahead and takes bends at 0.65 g
			var plan := kmh / 3.6
			for k in 8:
				var d := v * 0.25 * k
				plan = minf(plan, sqrt(6.4 / maxf(_curv(w, s + d), 1e-4) + 2.0 * 5.0 * d))
			_input(1.0 if v < plan else 0.0, 1.0 if v > plan + 2.0 else 0.0, bike.steer)
			if n % 12 == 0:
				var l := bike.global_transform.affine_inverse() * (w.respawn_transform(s + 6.0 + v * 0.75) * Vector3(1.2, 0, 0))
				var a := _aim(l, v)
				bike.steer = signf(a) if absf(a) > (0.3 if bike.steer == 0.0 else 0.2) else 0.0
			if bike.fallen or w.is_out_of_world(bike.global_position):
				await _wait(1.0)
				bike.reset_to(w.respawn_transform(s))
				await _wait(0.2)
		print("  %s, thumb steering, up to %.0f km/h: %.0f m in %.0f s, %d falls, beside the road %.1f %%, hits %s" % [world_id, kmh, done, n * DT, falls, 100.0 * wide / n, hits.slice(0, 6)])
		_check("up to %.0f km/h: falls without a hard hit" % kmh, soft, 0, 0)
	w.queue_free()
	await physics_frame


## Steering a careful rider gives to reach the point l (bike space): the curve through it, as a share of full lean.
func _aim(l: Vector3, v: float) -> float:
	var flat := bike.global_basis * l
	var fwd := -bike.global_basis.z
	var x := Vector2(fwd.x, fwd.z).normalized().cross(Vector2(flat.x, flat.z))
	var want := clampf(absf(v * v * 2.0 * x / maxf(l.length_squared(), 1.0)) / (bike.spec.mu_lat * bike.spec.lean_use * 9.81), 0.0, 1.0)
	if v < 7.0:
		want = clampf(absf(2.0 * x / maxf(l.length_squared(), 1.0)) * bike.spec.wheelbase / tan(bike.spec.steer_max), 0.0, 1.0)
	var k: float = bike.spec.steer_soft
	return signf(x) * (sqrt((1.0 - k) * (1.0 - k) + 4.0 * k * want) - (1.0 - k)) / (2.0 * k)


func _curv(w: OpenWorld, s: float) -> float:
	var p := w.respawn_transform(s - 7.0).origin
	var q := w.respawn_transform(s).origin
	var r := w.respawn_transform(s + 7.0).origin
	return absf(Vector2(q.x - p.x, q.z - p.z).angle_to(Vector2(r.x - q.x, r.z - q.z))) / 7.0
