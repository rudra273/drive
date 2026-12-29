extends SceneTree
## Formula GP handling with formula/formula_spec.gd, headless: acceleration, 340+ km/h top speed, carbon braking,
## aerodynamic downforce lateral-G gain with speed, and kerb/ripple stability.
## HEAVY_MAX=170 tools/heavy.sh godot --headless --fixed-fps 120 -s res://tests/formula_drive_test.gd      Exit code 1 on failure.

const DT := 1.0 / 120.0
var car: Vehicle
var fails := 0
var hits: Array[float] = []
var only := ""
var tweak := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for a: String in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv[0] == "only": only = kv[1]
		elif kv.size() == 2: tweak[kv[0]] = str_to_var(kv[1])
	var base := _ground(Vehicle.Surface.ASPHALT)
	_new_car()
	if only == "" or "figures" in only: await _figures()
	if only == "" or "aero" in only: await _aero_cornering()
	base.free()
	if only == "" or "kerbs" in only: await _kerbs()
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _check(what: String, v: float, lo: float, hi: float) -> void:
	var good := v >= lo and v <= hi
	fails += 0 if good else 1
	print("  %s %-52s %9.3f  [%s .. %s]" % ["ok  " if good else "FAIL", what, v, lo, hi])


func _ground(surface: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(24000, 10, 24000)
	cs.shape = box
	b.add_child(cs)
	b.position.y = -5.0
	b.set_meta(&"surface", surface)
	root.add_child(b)
	return b


func _new_car() -> void:
	car = (load("res://vehicle/vehicle.tscn") as PackedScene).instantiate() as Vehicle
	car.spec = FormulaSpec.new()
	for k: String in tweak: car.spec.set(k, tweak[k])
	car.dims_path = FormulaVisual.DIMS_PATH
	root.add_child(car)
	car.impact.connect(func(s: float, _p: Vector3) -> void: hits.append(s))


func _tick() -> void:
	await physics_frame
	if not (car.linear_velocity.is_finite() and car.position.is_finite() and is_finite(car.rpm)):
		print("  FAIL NaN/inf in vehicle state")
		quit(1)
		await create_timer(9.0).timeout


func _wait(sec: float) -> void:
	for i in int(sec / DT): await _tick()


func _input(t: float, b: float, s: float, h := 0.0) -> void:
	car.throttle = t; car.brake = b; car.steer = s; car.handbrake = h


func _hold(v: float) -> void:
	car.throttle = clampf((v - car.forward_speed) * 0.45 + 0.18, 0.0, 1.0)
	car.brake = clampf((car.forward_speed - v - 1.5) * 0.18, 0.0, 1.0)


func _roll_to(kmh: float, at := Vector3.ZERO) -> void:
	_input(0, 0, 0)
	car.nitro = false
	car.reset_to(Transform3D(Basis.IDENTITY, at))
	await _wait(0.4)
	var v := kmh / 3.6
	car.linear_velocity = Vector3(0, 0, -v)
	for i in 4: car._om[i] = v / car._rad[i]
	var g_cnt: int = (car.spec as VehicleSpec).gears.size()
	car._set_gear(clampi(1 + int(kmh / 45.0), 1, g_cnt))
	for i in 90:
		_hold(v)
		await _tick()


func _lean() -> float: return absf(rad_to_deg(asin(clampf(car.global_basis.x.y, -1.0, 1.0))))


func _figures() -> void:
	print("--- Formula GP asphalt figures")
	car.reset_to(Transform3D.IDENTITY)
	await _wait(1.5)
	_check("ride height m", car.position.y, -0.025, 0.025)
	_check("at rest m/s", car.speed, 0.0, 0.01)

	_input(1, 0, 0)
	var t := 0.0
	var t100 := -1.0
	var t200 := -1.0
	while t200 < 0.0 and t < 18.0:
		await _tick()
		t += DT
		if t100 < 0.0 and car.speed >= 100.0 / 3.6:
			t100 = t
		if t200 < 0.0 and car.speed >= 200.0 / 3.6:
			t200 = t
	_check("0-100 km/h s", t100, 1.8, 3.6)
	_check("0-200 km/h s", t200, 4.0, 7.6)

	await _wait(26.0)
	var vmax := car.speed * 3.6
	_check("top speed km/h", vmax, 320.0, 368.0)
	_check("  in top gear", car.gear, 8, 8)
	var max_hub_y := 0.0
	for w: WheelState in car.wheels:
		max_hub_y = maxf(max_hub_y, w.hub_local.y)
	_check("  aero squat without hitting bump stops (hub y)", max_hub_y, 0.370, 0.410)

	car.nitro_level = 1.0
	car.nitro = true
	await _wait(3.0)
	_check("  with ERS/nitro km/h", car.speed * 3.6, 345.0, 405.0)
	car.nitro = false

	await _roll_to(100.0)
	var p100 := car.position
	_input(0, 1, 0)
	t = 0.0
	while car.speed > 0.1 and t < 8.0:
		await _tick()
		t += DT
	_check("100-0 km/h braking m", car.position.distance_to(p100), 15.0, 30.0)

	await _roll_to(200.0)
	var p200 := car.position
	_input(0, 1, 0)
	t = 0.0
	while car.speed > 0.1 and t < 10.0:
		await _tick()
		t += DT
	_check("200-0 km/h aero braking m", car.position.distance_to(p200), 50.0, 102.0)

	var peak := 0.0
	var tc: PackedFloat64Array = (car.spec as VehicleSpec).torque_curve
	for k in tc.size():
		peak = maxf(peak, tc[k] * k * 500.0 / 7121.0)
	_check("engine peak hp", peak, 825.0, 880.0)


func _aero_cornering() -> void:
	print("--- Formula GP aerodynamic downforce cornering")
	var g_low := 0.0
	var g_high := 0.0
	for kmh: float in [80.0, 165.0, 240.0]:
		await _roll_to(kmh)
		var lean := 0.0
		var lat_sum := 0.0
		var lat_n := 0
		var lat_peak := 0.0
		var lifted := 0
		for i in int(3.5 / DT):
			var ramp := clampf(float(i) / 45.0, 0.0, 1.0)
			car.steer = ramp * (1.0 if kmh < 120.0 else (0.72 if kmh < 200.0 else 0.55))
			_hold(kmh / 3.6)
			await _tick()
			lean = maxf(lean, _lean())
			var g := absf(car.accel_g.x)
			lat_peak = maxf(lat_peak, g)
			if i > int(1.0 / DT):
				lat_sum += g
				lat_n += 1
			lifted = maxi(lifted, car.wheels.filter(func(w: WheelState) -> bool: return not w.grounded).size())
		var lat_avg := lat_sum / maxf(float(lat_n), 1.0)
		if kmh < 100.0: g_low = lat_peak
		if kmh > 220.0: g_high = lat_peak
		print("  at %3.0f km/h: peak %.2f g, sustained %.2f g, roll %.2f deg, lifted %d" % [kmh, lat_peak, lat_avg, lean, lifted])
		_check("  flat F1 roll deg at %.0f km/h" % kmh, lean, 0.0, 3.5)
		_check("  planted wheels lifted at %.0f km/h" % kmh, float(lifted), 0.0, 1.0)
	_check("high-speed downforce lateral-G gain (240 vs 80 km/h)", g_high - g_low, 0.65, 3.50)
	_check("peak high-speed cornering g", g_high, 2.50, 5.20)


func _kerbs() -> void:
	print("--- FIA serrated kerbs & track undulations at 180 km/h")
	var n := 321
	var h := PackedFloat32Array()
	h.resize(n * n)
	for z in n:
		for x in n:
			var edge := clampf(minf(minf(x, z), minf(n - 1 - x, n - 1 - z)) / 10.0, 0.0, 1.0)
			# 35 mm serrated kerb ripple under left wheels + gentle 6 cm track wave
			var kerb := 0.018 * sin(float(z) * 1.9) if x < 161 else 0.0
			h[z * n + x] = edge * (0.04 * sin(float(z) * 0.12) + kerb)
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = n
	hm.map_depth = n
	hm.map_data = h
	cs.shape = hm
	b.add_child(cs)
	b.set_meta(&"surface", Vehicle.Surface.ASPHALT)
	root.add_child(b)

	await _roll_to(180.0, Vector3(0.0, 0.15, 140.0))
	var lean := 0.0
	var drift := 0.0
	var ticks := 0
	while car.position.z > -135.0 and ticks < 120 * 15:
		_hold(180.0 / 3.6)
		var aim := car.global_basis.inverse() * Vector3(-car.position.x, 0.0, -18.0)
		car.steer = clampf(atan2(aim.x, -aim.z) * 1.8, -0.5, 0.5)
		await _tick()
		ticks += 1
		lean = maxf(lean, _lean())
		drift = maxf(drift, absf(car.position.x))
	_check("  crossed kerb strip", car.position.z, -150.0, -130.0)
	_check("  kerb roll deg", lean, 0.0, 6.0)
	_check("  kerb tracking error m", drift, 0.0, 1.5)
	b.free()
