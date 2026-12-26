extends SceneTree
## Headless vehicle-dynamics test.
## tools/heavy.sh godot --headless --fixed-fps 120 --script res://tests/vehicle_test.gd [-- case case ...]
## Cases: see CASES. No argument runs them all. Exit code 1 when an assertion fails.

const CASES: PackedStringArray = ["rest", "launch", "launch_notc", "brake", "topspeed", "skidpad", "slope", "autohold",
	"oversteer", "slalom", "response", "highspeed", "signs", "autodir", "manual", "yank", "ice", "seams", "kerb", "wall", "drop", "locked", "nitro", "perf"]
const DT := 1.0 / 120.0
const Car := preload("res://vehicle/vehicle.gd") # by path: works before the project was ever imported

var car: Car
var ground: StaticBody3D
var fails := 0
var shifts: Array[int] = []
var hits: Array[float] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var want := OS.get_cmdline_user_args()
	for c in CASES:
		if want.is_empty() or c in want:
			await _setup()
			print("--- ", c)
			await call("_t_" + c)
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _setup() -> void:
	if car != null:
		car.queue_free()
		ground.queue_free()
		await physics_frame
	ground = _box(Vector3(0, -5, 0), Vector3(12000, 10, 12000), 0)
	root.add_child(ground)
	car = (load("res://vehicle/vehicle.tscn") as PackedScene).instantiate()
	root.add_child(car)
	shifts.clear()
	hits.clear()
	car.gear_changed.connect(func(g: int) -> void: shifts.append(g))
	car.impact.connect(func(s: float, _p: Vector3) -> void: hits.append(s))
	await _place(Transform3D.IDENTITY)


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
	car.reset_to(t)
	await _wait(1.0)


func _input(t: float, b: float, s: float, h := 0.0) -> void:
	car.throttle = t
	car.brake = b
	car.steer = s
	car.handbrake = h


func _tick() -> void:
	await physics_frame
	if not (car.linear_velocity.is_finite() and car.position.is_finite() and is_finite(car.rpm)
			and car.angular_velocity.is_finite() and is_finite(car.wheels[0].omega)):
		print("  FAIL NaN/inf in vehicle state")
		quit(1)
		await create_timer(9.0).timeout


func _wait(sec: float) -> void:
	for i in int(sec / DT):
		await _tick()


## Starts already rolling: velocity and wheel speeds set, highest sensible gear chosen by the gearbox.
func _roll(kmh: float) -> void:
	var v := kmh / 3.6
	await _place(Transform3D.IDENTITY)
	car.linear_velocity = Vector3(0, 0, -v)
	for i in 4:
		car._om[i] = v / car._rad[i]
	var g := 1
	while g < 7 and v / car._rad[2] * car.spec.gears[g - 1] * car.spec.final_drive * 9.549 > 6200.0:
		g += 1
	car._set_gear(g)
	_hold(v)
	for i in 60:
		_hold(v)
		await _tick()


func _hold(v: float) -> void:
	car.throttle = clampf((v - car.forward_speed) * 0.5 + 0.12, 0.0, 1.0)


func _check(what: String, value: float, lo: float, hi: float) -> void:
	var ok := value >= lo and value <= hi
	if not ok:
		fails += 1
	print("  %s %-44s %9.3f  [%s .. %s]" % ["ok  " if ok else "FAIL", what, value, lo, hi])


func _true(what: String, ok: bool) -> void:
	if not ok:
		fails += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", what])


func _beta() -> float:
	var v := car.linear_velocity * car.global_transform.basis
	return rad_to_deg(atan2(v.x, -v.z))


func _yaw_right() -> float:
	return -(car.angular_velocity * car.global_transform.basis).y


func _t_rest() -> void:
	print("  wheelbase %.3f, track %.3f/%.3f, radius %.3f/%.3f" % [car.spec.wheelbase, car.spec.track_front, car.spec.track_rear, car.spec.radius_front, car.spec.radius_rear])
	var y := car.position.y
	var peak := 0.0
	for i in 240:
		await _tick()
		peak = maxf(peak, car.linear_velocity.length() + car.angular_velocity.length())
	_check("ride height offset m", y, -0.02, 0.02)
	_check("residual motion m/s + rad/s", peak, 0.0, 0.003)
	var f := car.wheels[0].load + car.wheels[1].load
	var r := car.wheels[2].load + car.wheels[3].load
	_check("total wheel load N", f + r, 1450 * 9.7, 1450 * 9.9)
	_check("front share", f / (f + r) - car.spec.front_weight, -0.01, 0.01)
	_check("idle rpm", car.rpm, 780, 920)


func _launch(label: String) -> float:
	_input(1, 0, 0)
	var t := 0.0
	var t50 := 0.0
	var peak := 0.0
	var slip := 0.0
	while car.speed < 100 / 3.6 and t < 15.0:
		await _tick()
		t += DT
		peak = maxf(peak, -car.accel_g.z)
		slip = maxf(slip, car.wheels[2].slip_ratio)
		if t50 == 0.0 and car.speed > 50 / 3.6:
			t50 = t
	print("  %s 0-50 %.2f s, 0-100 %.2f s, peak %.2f g, peak slip %.2f, gear %d, drift x %.2f m" % [label, t50, t, peak, slip, car.gear, car.position.x])
	return t


func _t_launch() -> void:
	var t := await _launch("TC on ")
	_check("0-100 km/h s", t, 4.0, 5.0)
	_check("straight-line drift m", absf(car.position.x), 0.0, 0.3)
	while car.speed < 200 / 3.6 and t < 40.0:
		await _tick()
		t += DT
	_check("0-200 km/h s", t, 11.0, 17.0)


func _t_launch_notc() -> void:
	car.tc_on = false
	car.esc_on = false
	var t := await _launch("TC off")
	_check("0-100 km/h s, TC off", t, 4.0, 6.5)


func _stop() -> Array[float]:
	while car.speed > 100.0 / 3.6:
		await _tick()
	var p := car.position
	var t := 0.0
	var lock := 0.0
	var act := false
	while car.speed > 0.1 and t < 9.0:
		await _tick()
		t += DT
		act = act or car.abs_active
		lock = minf(lock, car.wheels[0].slip_ratio)
	return [car.position.distance_to(p), t, lock, 1.0 if act else 0.0, absf(rad_to_deg(car.rotation.y))]


func _t_brake() -> void:
	await _roll(104)
	_input(0, 1, 0)
	var a := await _stop()
	print("  ABS on : %.1f m, %.2f s, yaw %.1f deg" % [a[0], a[1], a[4]])
	_check("100-0 km/h m, ABS on", a[0], 32, 38)
	_true("abs_active was reported", a[3] > 0.5)
	car.abs_on = false
	await _roll(104)
	_input(0, 1, 0)
	var b := await _stop()
	print("  ABS off: %.1f m, %.2f s, yaw %.1f deg" % [b[0], b[1], b[4]])
	_true("wheels lock without ABS", b[2] < -0.95)
	_check("extra distance locked m", b[0] - a[0], 1.0, 20.0)
	# steering while braking hard must still work with ABS
	car.abs_on = true
	await _roll(100)
	_input(0, 1, 0.6)
	await _wait(1.2)
	_check("ABS: heading change right while braking deg", -rad_to_deg(car.rotation.y), 8, 90)


func _t_topspeed() -> void:
	await _roll(240)
	_input(1, 0, 0)
	var last := 0.0
	for i in 60:
		await _wait(1.0)
		if car.speed - last < 0.01 and i > 5:
			break
		last = car.speed
	print("  gear %d, %.0f rpm" % [car.gear, car.rpm])
	_check("top speed km/h", car.speed * 3.6, 270, 300)


func _t_skidpad() -> void:
	# A driver holds a 45 m radius right-hand circle while speed rises slowly; best 1 s average counts.
	const R := 45.0
	car.esc_on = false
	await _roll(50)
	var centre := car.position + car.global_transform.basis.x * R
	var v := 50.0 / 3.6
	var best := 0.0
	var acc := 0.0
	var n := 0
	var prev_e := 0.0
	var best_beta := 0.0
	var df := 0.0
	var dr := 0.0
	for i in 120 * 40:
		v += 0.35 * DT
		_hold(v)
		var d := car.position - centre
		d.y = 0.0
		var e := d.length() - R # + = too wide
		car.steer = clampf(0.35 + e * 0.35 + (e - prev_e) / DT * 0.25, -1, 1)
		prev_e = e
		await _tick()
		if absf(e) > 1.5:
			break
		acc += car.speed * car.speed / d.length() / 9.81
		n += 1
		if n == 120:
			if acc / 120.0 > best:
				best = acc / 120.0
				best_beta = _beta()
				df = car.wheels[0].slip_angle
				dr = car.wheels[2].slip_angle
			acc = 0.0
			n = 0
	print("  left circle at %.1f km/h; body slip %.1f deg, slip angles F %.1f R %.1f deg, steer %.1f deg" % [
		car.speed * 3.6, best_beta, rad_to_deg(df), rad_to_deg(dr), rad_to_deg(car.steer_angle)])
	_check("skidpad g", best, 0.95, 1.15)
	_true("understeers at the limit (front slip > rear slip)", absf(df) > absf(dr))


func _slope(angle: float, heading: float) -> Transform3D:
	var tilt := Basis(Vector3.RIGHT, angle)
	return Transform3D(tilt * Basis(Vector3.UP, heading), Vector3.ZERO)


func _t_slope() -> void:
	var a := atan(0.10)
	ground.transform = Transform3D(Basis(Vector3.RIGHT, a), Basis(Vector3.RIGHT, a) * Vector3(0, -5, 0))
	car.auto_gears = false
	car.spec.auto_hold = false
	for h: float in [0.0, PI, PI / 2, 0.7]:
		car.reset_to(_slope(a, h))
		_input(0, 1, 0)
		await _wait(2.0)
		var p := car.position
		var peak := 0.0
		for i in 1200:
			await _tick()
			peak = maxf(peak, car.linear_velocity.length())
		_check("heading %3.0f: creep in 10 s, mm" % rad_to_deg(h), car.position.distance_to(p) * 1000.0, 0, 2)
		_check("heading %3.0f: peak speed mm/s" % rad_to_deg(h), peak * 1000.0, 0, 3)
	# handbrake only
	car.reset_to(_slope(a, 0.0))
	_input(0, 0, 0, 1)
	await _wait(2.0)
	var q := car.position
	await _wait(5.0)
	_check("handbrake: creep in 5 s, mm", car.position.distance_to(q) * 1000.0, 0, 2)
	# hill start: must climb without rolling back far, and roll when released
	car.auto_gears = true
	car.reset_to(_slope(a, PI if (_slope(a, 0) .basis.z).y > 0 else 0.0))
	_input(0, 0.15, 0)
	await _wait(1.0)
	_input(0.5, 0, 0)
	await _wait(3.0)
	_check("hill start 50 % throttle, km/h after 3 s", car.speed * 3.6, 20, 80)


func _t_autohold() -> void:
	var a := atan(0.10)
	ground.transform = Transform3D(Basis(Vector3.RIGHT, a), Basis(Vector3.RIGHT, a) * Vector3(0, -5, 0))
	car.reset_to(_slope(a, 0.4))
	await _wait(2.0)
	var p := car.position
	await _wait(5.0)
	_check("no pedals on 10 % slope: creep mm", car.position.distance_to(p) * 1000.0, 0, 2)
	_check("gear stays 1", car.gear, 1, 1)


func _power_turn(on: bool) -> Array[float]:
	car.tc_on = on
	car.esc_on = on
	await _roll(60)
	car.steer = 0.7
	for i in 90:
		_hold(60 / 3.6)
		await _tick()
	car.throttle = 1.0
	var peak := 0.0
	var spin := 0.0
	var esc := false
	for i in 360:
		await _tick()
		peak = maxf(peak, absf(_beta()))
		spin = maxf(spin, car.wheels[2].slip_ratio)
		esc = esc or car.esc_active or car.tc_active
	return [peak, spin, 1.0 if esc else 0.0]


func _t_oversteer() -> void:
	var off := await _power_turn(false)
	print("  assists off: body slip %.1f deg, wheel slip %.2f" % [off[0], off[1]])
	_check("assists off: peak body slip deg", off[0], 25, 180)
	var on := await _power_turn(true)
	print("  assists on : body slip %.1f deg, wheel slip %.2f" % [on[0], on[1]])
	_check("assists on: peak body slip deg", on[0], 0, 12)
	_true("assists reported active", on[2] > 0.5)
	# off, but the driver countersteers and lifts: must be catchable
	car.tc_on = false
	car.esc_on = false
	await _roll(60)
	car.steer = 0.7
	for i in 60:
		_hold(60 / 3.6)
		await _tick()
	car.throttle = 1.0
	var t := 0
	while absf(_beta()) < 15.0 and t < 360:
		await _tick()
		t += 1
	var peak := 0.0
	for i in 360:
		var b := _beta()
		car.throttle = 0.15
		car.steer = clampf(b / 12.0 - _yaw_right() * 0.8, -1, 1)
		await _tick()
		peak = maxf(peak, absf(b))
	_check("caught slide: peak deg", peak, 15, 60)
	_check("caught slide: final deg", absf(_beta()), 0, 4)


func _t_slalom() -> void:
	# full-lock flicks at 110 km/h, as a touch player does
	await _roll(110)
	var peak := 0.0
	for i in 720:
		car.steer = 1.0 if (i / 90) % 2 == 0 else -1.0
		_hold(110 / 3.6)
		await _tick()
		peak = maxf(peak, absf(_beta()))
	_check("ESC on, full-lock flicks: peak body slip deg", peak, 0, 14)
	_true("car upright", car.global_transform.basis.y.y > 0.95)


## Full touch-style steering input at 100 km/h: how fast does it bite and how hard does it hold.
func _t_response() -> void:
	for esc: bool in [true, false]:
		car.esc_on = esc
		await _roll(100)
		car.steer = 1.0
		var t := 0.0
		var t80 := 0.0
		var active := 0
		while t < 2.0:
			_hold(100 / 3.6)
			await _tick()
			t += DT
			active += 1 if car.esc_active else 0
			if t80 == 0.0 and car.accel_g.x > 0.8:
				t80 = t
		print("  ESC %s: %.2f g after 2 s at %.0f km/h, ESC working %.0f %% of the time, body slip %.1f deg, roll %.1f deg" % [
			"on " if esc else "off", car.accel_g.x, car.speed * 3.6, active / 2.4, _beta(), rad_to_deg(asin(car.global_transform.basis.x.y))])
		_check("time to 0.8 g, s", t80, 0.1, 0.5)
		_check("held lateral g", car.accel_g.x, 0.9, 1.2)


func _t_highspeed() -> void:
	for esc: bool in [true, false]:
		car.esc_on = esc
		await _roll(200)
		var tag := "ESC on " if esc else "ESC off"
		car.steer = 0.15
		var peak := 0.0
		for i in 60:
			_hold(200 / 3.6)
			await _tick()
		for i in 120:
			_hold(200 / 3.6)
			await _tick()
			peak = maxf(peak, _yaw_right())
		var steady := _yaw_right()
		_check(tag + " step: yaw rate deg/s", rad_to_deg(steady), 1, 12)
		_check(tag + " step: overshoot ratio", peak / steady, 1.0, 1.25)
		_check(tag + " step: body slip deg", absf(_beta()), 0, 4)
		car.steer = 0.0
		for i in 180:
			_hold(200 / 3.6)
			await _tick()
		_check(tag + " settles: |yaw| deg/s", absf(rad_to_deg(_yaw_right())), 0, 0.2)
		await _roll(200)
		car.steer = 1.0
		var b := 0.0
		for i in 240:
			_hold(200 / 3.6)
			await _tick()
			b = maxf(b, absf(_beta()))
		_check(tag + " full lock at 200: body slip deg", b, 0, 12 if esc else 25)


func _t_signs() -> void:
	await _roll(40)
	car.steer = 0.4
	await _wait(1.0)
	_true("steer +1 moves the car to +X", car.position.x > 0.2)
	_true("steer +1 yaws right", _yaw_right() > 0.05)
	_true("steer_angle positive, inner (right) wheel steers more", car.steer_angle > 0 and car.wheels[1].steer > car.wheels[0].steer)
	_true("forward is -Z", car.position.z < -3)
	_true("omega positive rolling forward", car.wheels[0].omega > 5)
	_true("load moves to the left in a right turn", car.wheels[0].load > car.wheels[1].load + 100)
	_true("accel_g.x positive in a right turn", car.accel_g.x > 0.1)
	_true("hub: left sits higher in the body (compressed)", car.wheels[0].hub_local.y > car.wheels[1].hub_local.y)
	_true("no speed bleed", car.speed > 5)


func _t_autodir() -> void:
	await _roll(40)
	_input(0, 1, 0)
	await _wait(1.6)
	_check("stopped, km/h", car.speed * 3.6, 0, 8)
	await _wait(2.0)
	_check("reverse gear engaged", car.gear, -1, -1)
	_check("reversing km/h", -car.forward_speed * 3.6, 10, 60)
	_input(1, 0, 0)
	await _wait(3.5)
	_true("throttle brakes, then drives forward", car.gear >= 1 and car.forward_speed > 3)
	_input(0, 1, 0)
	await _wait(0.8)
	_input(0, 0, 0)
	await _wait(3.0)
	print("  gears: ", shifts)
	_check("max rpm in range", car.rpm, 700, 7700)


func _t_manual() -> void:
	car.auto_gears = false
	_input(1, 0, 0)
	await _wait(5.0)
	_check("stays in 1st on the limiter", car.gear, 1, 1)
	_true("on_limiter reported", car.on_limiter)
	_check("limiter holds rpm", car.rpm, 7000, 7600)
	car.shift_up()
	await _wait(1.0)
	_check("2nd: rpm dropped", car.rpm, 4000, 6000)
	var v := car.speed
	await _wait(1.0)
	_true("2nd pulls", car.speed > v + 1)
	await _wait(1.5)
	car.shift_down()
	_check("over-rev downshift refused", car.gear, 2, 2)
	_input(0, 1, 0)
	await _wait(5.0)
	_check("brake holds, no auto reverse", car.gear, 2, 2)
	_check("standing with idle, no stall", car.rpm, 750, 1000)
	car.shift_down()
	car.shift_down()
	_check("1st -> R when stopped", car.gear, -1, -1)
	# automatic: no hunting at steady throttle, kickdown works
	car.auto_gears = true
	await _roll(100)
	for i in 600:
		_hold(100 / 3.6)
		await _tick()
	var steady := car.gear
	shifts.clear()
	for i in 1200:
		_hold(100 / 3.6)
		await _tick()
	_check("cruise 100: gear changes in 10 s", shifts.size(), 0, 1)
	car.throttle = 1.0
	await _wait(1.2)
	print("  cruise gear %d -> kickdown gear %d, %.0f rpm" % [steady, car.gear, car.rpm])
	_true("kickdown by 2 or more", car.gear <= steady - 2)


## Highest rpm the current forward gear would need at the car's real ground speed, whatever the wheels do.
func _implied() -> float:
	return 0.0 if car.gear < 1 else car.speed / car._rad[2] * car.spec.gears[car.gear - 1] * car.spec.final_drive * 9.549


## Handbrake yank at 120 km/h: locked wheels and a sideways or backwards car must not fool the gearbox.
func _t_yank() -> void:
	for mode: Array in [["auto", true, true, 0.0], ["auto, assists off", true, false, 0.0], ["auto, foot brake too", true, false, 1.0],
			["manual, spamming shift_down", false, false, 0.0]]:
		var tag: String = mode[0]
		car.auto_gears = mode[1]
		car.tc_on = mode[2]
		car.esc_on = mode[2]
		await _roll(120)
		shifts.clear()
		var start := car.gear
		var worst := 0.0
		var beta := 0.0
		var low := 9
		_input(0, mode[3], 0.8, 1)
		for i in 180:
			if not car.auto_gears and i % 10 == 0:
				car.shift_down()
			await _tick()
			worst = maxf(worst, _implied())
			beta = maxf(beta, absf(_beta()))
			if car.speed > 8.0:
				low = mini(low, car.gear)
		var v := car.speed * 3.6
		# let go and coast through the rest of the slide until it is straight or stopped
		_input(0, 0, 0)
		var t := 0.0
		while t < 12.0 and car.speed > 1.0 and (absf(_beta()) > 6.0 or absf(_yaw_right()) > 0.1 or t < 0.3):
			await _tick()
			t += DT
			worst = maxf(worst, _implied())
			if car.speed > 8.0:
				low = mini(low, car.gear)
		var v2 := car.speed * 3.6
		if not car.auto_gears:
			car.auto_gears = true
			car._manual_hold = 0.0
		car.throttle = 1.0
		var back := car.forward_speed < -1.0 # a half spin leaves it rolling backwards
		var turn := 0.0
		while car.forward_speed < 1.0 and turn < 9.0:
			await _tick()
			turn += DT
			worst = maxf(worst, _implied())
		_check(tag + ": full throttle to moving forward, s", turn, 0, 3)
		if back:
			v2 = 0.0
		for i in 600:
			await _tick()
			worst = maxf(worst, _implied())
		print("  %s: gear %d, slide %.0f deg, %.0f km/h at release, %.0f km/h when settled, then gear %d at %.0f km/h, shifts %s" % [
			tag, start, beta, v, v2, car.gear, car.speed * 3.6, shifts])
		_check(tag + ": max ground-speed rpm", worst, 0, car.redline * 1.03)
		_true(tag + ": never reverse while moving", low >= 1)
		_true(tag + ": accelerates away", car.gear >= 1 and car.forward_speed * 3.6 > maxf(60.0, v2 + 20.0))


## Low-grip surface: same car on wet-grass grip.
func _t_ice() -> void:
	ground.set_meta("surface", 3)
	await _roll(80)
	_true("surface read from meta", car.wheels[0].surface == 3)
	_input(0, 1, 0)
	var p := car.position
	var t := 0.0
	while car.speed > 0.2 and t < 12:
		await _tick()
		t += DT
	_check("grass 80-0 km/h m", car.position.distance_to(p), 35, 80)
	await _place(car.global_transform)
	_input(1, 0, 0)
	await _wait(3.0)
	_check("grass: full throttle 3 s km/h", car.speed * 3.6, 15, 60)


func _t_seams() -> void:
	# road as a trimesh of 2 m cells, gently undulating normals are absent: it is exactly flat, only seams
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
	await _roll(150)
	var peak := 0.0
	var pitch := 0.0
	for i in 600:
		_hold(150 / 3.6)
		await _tick()
		peak = maxf(peak, absf(car.linear_velocity.y))
		pitch = maxf(pitch, absf(car.angular_velocity.x))
	_check("trimesh seams at 150: vertical speed m/s", peak, 0, 0.02)
	_check("trimesh seams at 150: pitch rate rad/s", pitch, 0, 0.02)
	_check("no impacts", hits.size(), 0, 0)
	body.queue_free()


func _t_kerb() -> void:
	var k := _box(Vector3(1.6, -0.01, -150), Vector3(1.6, 0.12, 200), 1) # 5 cm step under the right wheels
	root.add_child(k)
	await _roll(120)
	var peak := 0.0
	var seen := false
	for i in 360:
		_hold(120 / 3.6)
		await _tick()
		peak = maxf(peak, absf(_beta()))
		seen = seen or car.wheels[1].surface == 1
	_true("kerb surface seen", seen)
	_check("kerb strike at 120: body slip deg", peak, 0, 5)
	_check("lateral displacement m", absf(car.position.x), 0, 4)
	_check("no body contact", hits.size(), 0, 0)
	k.queue_free()


func _t_wall() -> void:
	var k := _box(Vector3(0, 1, -60), Vector3(40, 4, 1), 5)
	root.add_child(k)
	await _roll(60)
	await _wait(6.0)
	print("  impacts: ", hits.slice(0, 5))
	_true("impact signal fired", hits.size() > 0)
	_check("impact strength (hit at ~16 m/s)", hits.max() if hits.size() > 0 else 0.0, 5, 30)
	_true("car did not pass the wall", car.position.z > -60)
	k.queue_free()


func _t_drop() -> void:
	car.reset_to(Transform3D(Basis(Vector3(0, 0, 1), 0.15), Vector3(0, 1.5, 0)))
	_true("reset_to moves at once", car.position.y > 1.4)
	await _wait(0.2)
	_true("airborne: wheels not grounded", not car.wheels[0].grounded)
	await _wait(4.0)
	_check("1.5 m drop: settled height m", car.position.y, -0.03, 0.03)
	_check("1.5 m drop: settled speed", car.linear_velocity.length(), 0, 0.01)
	_true("upright", car.global_transform.basis.y.y > 0.99)


func _t_locked() -> void:
	car.controls_locked = true
	_input(1, 0, 0.5)
	var p := car.position
	await _wait(3.0)
	_check("locked: moved mm", car.position.distance_to(p) * 1000, 0, 3)
	_true("locked: engine revs", car.rpm > 4000)
	car.controls_locked = false
	_input(1, 0, 0)
	await _wait(2.0)
	_check("released: km/h after 2 s", car.speed * 3.6, 35, 65)


func _t_nitro() -> void:
	var t0 := await _pull(false)
	_true("unused: never lit, bottle still full", not car.nitro_active and car.nitro_level == 1.0)
	var lit := [0]
	car.nitro_changed.connect(func(on: bool) -> void: lit[0] += 1 if on else 0)
	var t1 := await _pull(true)
	print("  100-160 km/h: %.2f s without, %.2f s with nitro" % [t0, t1])
	_check("100-160 km/h: share of the time without", t1 / t0, 0.5, 0.85)
	_check("lit once", lit[0], 1, 1)
	_check("straight while burning, m", absf(car.position.x), 0, 0.3)
	# empty: goes out, and holding the button does not relight it
	await _roll(100)
	car.nitro_level = 1.0
	car.nitro = true
	car.throttle = 1.0
	var burnt := 0
	for i in int(6.0 / DT):
		await _tick()
		burnt += 1 if car.nitro_active else 0
	_check("full bottle burns, s", burnt * DT, car.spec.nitro_burn - 0.1, car.spec.nitro_burn + 0.1)
	_true("held on empty: out", not car.nitro_active)
	car.nitro = false
	var low := car.nitro_level
	await _wait(3.0)
	_check("clean driving refills, per s", (car.nitro_level - low) / 3.0, 0.02, 0.03)
	# top speed stays sane
	await _roll(280)
	for i in int(20.0 / DT):
		car.nitro_level = 1.0
		car.nitro = true
		car.throttle = 1.0
		await _tick()
	_check("top speed held on nitro km/h", car.speed * 3.6, 295, 345)
	car.nitro = false
	# a slide refills much faster
	await _roll(90)
	car.esc_on = false
	car.nitro_level = 0.0
	car.linear_velocity = car.linear_velocity.rotated(Vector3.UP, 0.6)
	await _wait(0.6)
	_check("0.6 s slide refills", car.nitro_level, 0.02, 0.1)
	car.esc_on = true
	# lockouts
	await _roll(100)
	car.nitro_level = 1.0
	car.nitro_enabled = false
	car.nitro = true
	car.throttle = 1.0
	await _wait(0.5)
	_true("switched off: dead button, level untouched", not car.nitro_active and car.nitro_level == 1.0)
	car.nitro_enabled = true
	await _wait(0.1)
	_true("back on", car.nitro_active)
	car.brake = 1.0
	await _wait(0.05)
	_true("brakes put it out", not car.nitro_active)
	await _place(Transform3D.IDENTITY)
	car.controls_locked = true
	car.throttle = 1.0
	await _wait(0.5)
	_true("not on the start line", not car.nitro_active)
	car.controls_locked = false
	car.nitro = false


## Seconds from 100 to 160 km/h at full throttle.
func _pull(boost: bool) -> float:
	await _roll(100)
	car.nitro_level = 1.0
	car.throttle = 1.0
	car.nitro = boost
	var t := 0.0
	while car.speed * 3.6 < 160.0 and t < 15.0:
		await _tick()
		t += DT
	car.nitro = false
	return t


func _t_perf() -> void:
	await _roll(100)
	car.steer = 0.2
	car.throttle = 0.4
	car.set_physics_process(false)
	var t := Time.get_ticks_usec()
	for i in 2000:
		car._physics_process(DT)
	var us := (Time.get_ticks_usec() - t) / 2000.0
	car.set_physics_process(true)
	_check("cost per tick on this Mac, microseconds", us, 0, 250)
