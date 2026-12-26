extends SceneTree
## Buggy handling with buggy/buggy_spec.gd, headless: figures on asphalt, turns on gravel and sand, rough ground, jumps.
## HEAVY_MAX=170 tools/heavy.sh godot --headless --fixed-fps 120 -s res://tests/buggy_drive_test.gd      Exit code 1 on failure.
## Trying values: ... -- only=rough,jumps arb_front=9000 cg_height=0.55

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
	var base := _ground(0)
	_new_car()
	if only == "": await _figures()
	base.free()
	for s: int in [Vehicle.Surface.ASPHALT, Vehicle.Surface.GRAVEL, Vehicle.Surface.SAND]:
		if only != "" and not "turns" in only: break
		base = _ground(s)
		await _turns(["asphalt", "", "gravel", "", "sand"][s])
		base.free()
	if only == "" or "rough" in only: await _rough()
	if only == "" or "jumps" in only: await _jumps()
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
	box.size = Vector3(16000, 10, 16000)
	cs.shape = box
	b.add_child(cs)
	b.position.y = -5.0
	b.set_meta(&"surface", surface)
	root.add_child(b)
	return b


func _new_car() -> void:
	car = (load("res://vehicle/vehicle.tscn") as PackedScene).instantiate() as Vehicle
	car.spec = BuggySpec.new()
	for k: String in tweak: car.spec.set(k, tweak[k])
	car.dims_path = "res://buggy/buggy_dims.json"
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
	car.throttle = clampf((v - car.forward_speed) * 0.4 + 0.12, 0.0, 1.0)
	car.brake = clampf((car.forward_speed - v - 1.5) * 0.15, 0.0, 1.0)


func _roll_to(kmh: float, at := Vector3.ZERO) -> void:
	_input(0, 0, 0)
	car.nitro = false
	car.reset_to(Transform3D(Basis.IDENTITY, at))
	await _wait(0.5)
	var v := kmh / 3.6
	car.linear_velocity = Vector3(0, 0, -v)
	for i in 4: car._om[i] = v / car._rad[i]
	car._set_gear(clampi(1 + int(kmh / 45.0), 1, 5))
	for i in 60:
		_hold(v)
		await _tick()


func _lean() -> float: return absf(rad_to_deg(asin(clampf(car.global_basis.x.y, -1.0, 1.0))))


func _figures() -> void:
	print("--- asphalt figures")
	car.reset_to(Transform3D.IDENTITY)
	await _wait(2.0)
	_check("ride height m", car.position.y, -0.03, 0.03)
	_check("at rest m/s", car.speed, 0.0, 0.01)
	_input(1, 0, 0)
	var t := 0.0
	while car.speed < 100.0 / 3.6 and t < 20.0:
		await _tick()
		t += DT
	_check("0-100 km/h s", t, 4.0, 8.0)
	await _wait(45.0)
	_check("top speed km/h", car.speed * 3.6, 182.0, 200.0)
	_check("  in top gear", car.gear, 5, 5)
	car.nitro_level = 1.0
	car.nitro = true
	await _wait(3.4)
	_check("  with nitro km/h", car.speed * 3.6, 200.0, 245.0)
	car.nitro = false
	await _roll_to(100.0)
	var p := car.position
	_input(0, 1, 0)
	t = 0.0
	while car.speed > 0.1 and t < 12.0:
		await _tick()
		t += DT
	_check("100-0 km/h m", car.position.distance_to(p), 34.0, 56.0)
	var peak := 0.0
	for k in 14: peak = maxf(peak, car.spec.torque_curve[k] * k * 500.0 / 7121.0) # hp at the engine
	_check("engine hp", peak, 290.0, 315.0)


func _turns(name: String) -> void:
	print("--- turns on ", name)
	for kmh: float in [40.0, 70.0, 110.0]:
		for flick: bool in [false, true]:
			await _roll_to(kmh)
			var lean := 0.0
			var side := 0.0
			var body := 0.0
			var lifted := 0
			for i in int(6.0 / DT):
				car.steer = (1.0 if fmod(i * DT, 2.0) < 1.0 else -1.0) if flick else 1.0
				_hold(kmh / 3.6)
				await _tick()
				lean = maxf(lean, _lean())
				side = maxf(side, absf(car.accel_g.x))
				var b := car.linear_velocity * car.global_basis
				body = maxf(body, absf(rad_to_deg(atan2(b.x, maxf(-b.z, 1.0)))))
				lifted = maxi(lifted, car.wheels.filter(func(w: WheelState) -> bool: return not w.grounded).size())
			print("  %s at %d km/h: %.2f g, lean %.1f, body slip %.1f deg, wheels off the ground %d" % ["flicks" if flick else "full steering", kmh, side, lean, body, lifted])
			_check("  lean deg", lean, 0.0, 13.0)
			_check("  body slip deg", body, 0.0, 40.0)
			_check("  still going km/h", car.speed * 3.6, 18.0, 130.0)


## Heightmap: long swells with short washboard and random lumps, 25 cm up or down.
func _rough() -> void:
	print("--- rough sand")
	var n := 401
	var h := PackedFloat32Array()
	h.resize(n * n)
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.16
	for z in n:
		for x in n:
			var edge := clampf(minf(minf(x, z), minf(n - 1 - x, n - 1 - z)) / 10.0, 0.0, 1.0)
			h[z * n + x] = edge * (0.10 * sin(z * 0.55) + 0.05 * sin(x * 0.8 + z * 0.3) + 0.22 * noise.get_noise_2d(x, z))
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var hm := HeightMapShape3D.new()
	hm.map_width = n
	hm.map_depth = n
	hm.map_data = h
	cs.shape = hm
	b.add_child(cs)
	b.set_meta(&"surface", Vehicle.Surface.SAND)
	root.add_child(b)
	for kmh: float in [40.0, 80.0, 110.0]:
		await _roll_to(kmh, Vector3(0.0, 0.35, 185.0))
		hits.clear()
		var lean := 0.0
		var pitch := 0.0
		var air := 0
		var ticks := 0
		var drift := 0.0
		while car.position.z > -175.0 and ticks < 120 * 45:
			_hold(kmh / 3.6)
			var aim := car.global_basis.inverse() * Vector3(-car.position.x, 0.0, -14.0)
			car.steer = clampf(atan2(aim.x, -aim.z) * 2.5, -1.0, 1.0)
			await _tick()
			ticks += 1
			lean = maxf(lean, _lean())
			pitch = maxf(pitch, absf(rad_to_deg(asin(clampf(car.global_basis.z.y, -1.0, 1.0)))))
			drift = maxf(drift, absf(car.position.x))
			air += int(car.wheels.all(func(w: WheelState) -> bool: return not w.grounded))
		print("  at %d km/h: %.1f s, %.0f %% airborne, off line %.1f m, hardest knock %.1f m/s" % [kmh, ticks * DT, air * 100.0 / ticks, drift, hits.max() if not hits.is_empty() else 0.0])
		_check("  got across", car.position.z, -190.0, -170.0)
		_check("  lean deg", lean, 0.0, 22.0)
		_check("  pitch deg", pitch, 0.0, 22.0)
		_check("  off line m", drift, 0.0, 6.0)
	b.free()


## A 1 m high ramp with a sheer end, taken straight and with one side only.
func _jumps() -> void:
	print("--- jumps")
	var g := _ground(Vehicle.Surface.SAND)
	for height: float in [0.5, 1.0]:
		for part: bool in [false, true]:
			var len := height * 6.0
			var ramp := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var hull := ConvexPolygonShape3D.new()
			var x0 := -0.0 if part else -4.0
			hull.points = PackedVector3Array([Vector3(x0, 0, 0), Vector3(4, 0, 0), Vector3(x0, 0, -len), Vector3(4, 0, -len), Vector3(x0, height, -len), Vector3(4, height, -len)])
			cs.shape = hull
			ramp.add_child(cs)
			ramp.position.z = -30.0
			ramp.set_meta(&"surface", Vehicle.Surface.GRAVEL)
			root.add_child(ramp)
			for kmh: float in ([45.0, 60.0, 80.0, 95.0, 110.0] if not part else [45.0]):
				if part and height > 0.6: continue
				await _roll_to(kmh)
				hits.clear()
				var lean := 0.0
				var pitch := 0.0
				var top := 0.0
				var air := 0.0
				for i in int(5.0 / DT):
					_hold(kmh / 3.6)
					await _tick()
					lean = maxf(lean, _lean())
					pitch = maxf(pitch, absf(rad_to_deg(asin(clampf(car.global_basis.z.y, -1.0, 1.0)))))
					top = maxf(top, car.position.y)
					air += DT if car.wheels.all(func(w: WheelState) -> bool: return not w.grounded) else 0.0
				print("  %.1f m ramp%s at %d km/h: %.2f s in the air, highest %.1f m, belly hit %.1f m/s" % [height, ", one side" if part else "", kmh, air, top, hits.max() if not hits.is_empty() else 0.0])
				_check("  lean deg", lean, 0.0, 30.0 if part else (12.0 if kmh < 90.0 else 20.0)) # above 90 km/h these are flights of 2 to 3 m
				_check("  pitch deg", pitch, 0.0, 34.0)
				_check("  upright and driving on km/h", car.speed * 3.6 * signf(car.global_basis.y.y - 0.95), 25.0, 130.0)
			ramp.free()
	g.free()
