class_name Vehicle
extends RigidBody3D
## Four-wheeled, rear-drive vehicle: the sports coupe by default, anything else through `spec` and `dims_path`
## (vehicle/registry.gd sets both before the node enters the tree). One ray per wheel for the suspension; tyres, wheel spin, clutch and diff run in
## SUBSTEPS internal steps per tick together with a 3-DoF (surge, sway, yaw) prediction of the body, and the
## mean force is handed to the physics engine. The tyre keeps a contact-patch deflection as state, so it is a
## relaxation-length model at speed and a damped spring at rest: a braked car stands still on a slope.

signal gear_changed(gear: int)
## strength = velocity change of the hit in m/s (1 = scrape, 10+ = crash); at = world position.
signal impact(strength: float, at: Vector3)
## The nitro lit (true) or went out (false).
signal nitro_changed(on: bool)

enum Surface { ASPHALT, KERB, GRAVEL, GRASS, SAND, BARRIER }

const _Wheel := preload("res://vehicle/wheel_state.gd")
const _Spec := preload("res://vehicle/vehicle_spec.gd")
const SUBSTEPS := 6
const TO_RPM := 30.0 / PI
const AIR := 1.2
const RAY_UP := 0.35 ## the ray starts this far above the hub

# --- inputs
var throttle := 0.0
var brake := 0.0
var steer := 0.0
var handbrake := 0.0
## Held to burn nitro. Only works while driving forwards on the throttle and off the brakes.
var nitro := false
# --- options
var auto_gears := true
var abs_on := true
var tc_on := true
var esc_on := true
## Holds the car on its brakes; the throttle still revs the engine (countdown).
var controls_locked := false
## Off in a Time Trial: the button does nothing and the level stands still.
var nitro_enabled := true:
	set(on):
		nitro_enabled = on
		if not on:
			_light_nitro(false)
@export var spec: _Spec
## Measured from the model; overrides the geometry in `spec`.
@export_file("*.json") var dims_path := "res://car/car_dims.json"
# --- telemetry
var speed := 0.0 ## m/s, never negative
var forward_speed := 0.0 ## m/s, negative when rolling backwards
var rpm := 850.0
var redline := 7400.0
var idle_rpm := 850.0
var gear := 1
var engine_load := 0.0
var on_limiter := false
var abs_active := false
var tc_active := false
var esc_active := false
var steer_angle := 0.0
var accel_g := Vector3.ZERO
var nitro_level := 1.0 ## 0..1, what is left in the bottle
var nitro_active := false ## burning right now
var wheels: Array[_Wheel] = []

# --- per-wheel hot state, order FL FR RL RR
var _rays: Array[RayCast3D] = []
var _om := PackedFloat64Array()
var _ux := PackedFloat64Array() ## contact patch deflection, m
var _uy := PackedFloat64Array()
var _n := PackedFloat64Array() ## load
var _vf := PackedFloat64Array() ## contact velocity at tick start
var _vs := PackedFloat64Array()
var _fx := PackedFloat64Array() ## wheel heading and right vector, body x/z parts, yaw levers
var _fz := PackedFloat64Array()
var _sx := PackedFloat64Array()
var _sz := PackedFloat64Array()
var _lf := PackedFloat64Array()
var _ls := PackedFloat64Array()
var _mux := PackedFloat64Array() ## mu * load
var _muy := PackedFloat64Array()
var _kx := PackedFloat64Array() ## 1 / (relaxation * peak slip)
var _ky := PackedFloat64Array()
var _tb := PackedFloat64Array() ## pedal + ESC brake torque (ABS-controlled)
var _th := PackedFloat64Array() ## handbrake + rolling resistance (not ABS-controlled)
var _rad := PackedFloat64Array()
var _iw := PackedFloat64Array()
var _rho := PackedFloat64Array() ## combined normalised slip, 1 = peak
var _al := PackedFloat64Array() ## summed tyre force over substeps
var _as := PackedFloat64Array()
var _flast := PackedFloat64Array()
var _ief := PackedFloat64Array()
var _z := PackedFloat64Array() ## suspension travel, + = bump
var _fs := PackedFloat64Array() ## damper + spring before ARB
var _phase := PackedFloat64Array()
var _nw: Array[Vector3] = [] ## smoothed contact normal, world
var _rc: Array[Vector3] = [] ## contact relative to CG, body space
var _fv: Array[Vector3] = []
var _sv: Array[Vector3] = []
var _col_id := PackedInt64Array()

var _state: PhysicsDirectBodyState3D
var _com := Vector3.ZERO
var _load0f := 0.0
var _load0r := 0.0
var _pb := 1.0 ## Pacejka B normalised so the peak is at 1
var _we := 89.0 ## engine rad/s
var _thr := 0.0
var _locked := false ## clutch closed
var _shift_t := 0.0
var _engage := 1.0
var _since_shift := 9.0
var _since_down := 9.0
var _manual_hold := 0.0
var _thr_slow := 0.0
var _limit_t := 0.0
var _limiting := false
var _swap_t := 0.0
var _steer_in := 0.0
var _v_prev := Vector3.ZERO
var _xf_prev := Transform3D.IDENTITY ## where it was at the tick before, for carry()
var _impact_cool := 0.0
var _fresh := true
var _nitro_wait := false ## ran dry with the button held: let go before it lights again
var _since_hit := 9.0


func _init() -> void:
	for i in 4:
		wheels.append(_Wheel.new())
		_nw.append(Vector3.UP)
		_rc.append(Vector3.ZERO)
		_fv.append(Vector3.FORWARD)
		_sv.append(Vector3.RIGHT)
	for a: PackedFloat64Array in [_om, _ux, _uy, _n, _vf, _vs, _fx, _fz, _sx, _sz, _lf, _ls, _mux, _muy, _kx, _ky,
			_tb, _th, _rad, _iw, _rho, _al, _as, _flast, _ief, _z, _fs, _phase]:
		a.resize(4)
	_col_id.resize(4)


func _ready() -> void:
	add_to_group("vehicle")
	spec = _Spec.new() if spec == null else spec.duplicate() as _Spec
	spec.load_dims(dims_path)
	process_physics_priority = 10 # after the game has written this tick's inputs
	mass = spec.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	_com = Vector3(0.0, spec.cg_height, (0.5 - spec.front_weight) * spec.wheelbase)
	center_of_mass = _com
	inertia = spec.inertia
	can_sleep = false
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	contact_monitor = true
	max_contacts_reported = 4
	continuous_cd = true
	var mat := PhysicsMaterial.new()
	mat.friction = 0.25
	mat.bounce = 0.05
	physics_material_override = mat
	_build_shape()
	var g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	_load0f = spec.mass * g * spec.front_weight * 0.5
	_load0r = spec.mass * g * (1.0 - spec.front_weight) * 0.5
	_pb = tan(PI / (2.0 * spec.shape_c))
	redline = spec.redline_rpm
	idle_rpm = spec.idle_rpm
	for i in 4:
		var front := i < 2
		_rad[i] = spec.radius_front if front else spec.radius_rear
		_iw[i] = spec.wheel_inertia_front if front else spec.wheel_inertia_rear
		var ray := RayCast3D.new()
		ray.enabled = false # updated by hand, once per tick
		ray.collision_mask = 1
		ray.position = _hub(i) + Vector3(0.0, RAY_UP, 0.0)
		ray.target_position = Vector3(0.0, -(RAY_UP + _rad[i] + spec.droop_travel), 0.0)
		add_child(ray)
		_rays.append(ray)
	_state = PhysicsServer3D.body_get_direct_state(get_rid())
	_clear_dynamics()


func shift_up() -> void:
	if controls_locked:
		return
	_manual_hold = 3.0
	if gear < 0:
		if forward_speed > -2.0:
			_set_gear(1)
	elif gear < spec.gears.size():
		_set_gear(gear + 1)


## Refused when it would over-rev the engine. From 1st it selects reverse (manual mode, nearly stopped).
func shift_down() -> void:
	if controls_locked:
		return
	_manual_hold = 3.0
	if gear > 1:
		if _ground_rpm(gear - 1) < redline * 1.02:
			_set_gear(gear - 1)
	elif gear == 1 and not auto_gears and speed < 2.0:
		_set_gear(-1)


## Puts the car at rest at t (origin = ground level between the axles) without an interpolation streak.
func reset_to(t: Transform3D) -> void:
	var o := t.orthonormalized()
	global_transform = o
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	if is_inside_tree():
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, o)
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	_clear_dynamics()
	if gear != 1:
		gear = 1
		gear_changed.emit(1)
	if is_inside_tree():
		reset_physics_interpolation()


## Takes the moving car somewhere else in one step: same speed, spin, gear, revs and tyre state, all turned with it.
## change leads from old to new world coordinates.
func carry(change: Transform3D) -> void:
	var o := (change * global_transform).orthonormalized()
	var v := change.basis * linear_velocity
	var w := change.basis * angular_velocity
	# What is drawn next lies between the last tick and this one, so the last tick has to be carried as well.
	_xf_prev = change * _xf_prev
	global_transform = _xf_prev
	reset_physics_interpolation()
	global_transform = o
	linear_velocity = v
	angular_velocity = w
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, o)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, v)
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, w)
	_v_prev = change.basis * _v_prev
	for i in 4:
		_nw[i] = change.basis * _nw[i]
		_col_id[i] = 0 # other ground
		wheels[i].contact = change * wheels[i].contact
		wheels[i].normal = change.basis * wheels[i].normal


func _clear_dynamics() -> void:
	for i in 4:
		_om[i] = 0.0
		_ux[i] = 0.0
		_uy[i] = 0.0
		_z[i] = 0.0
		_flast[i] = 0.0
		_rho[i] = 0.0
		_col_id[i] = 0 # re-read the surface meta
		_nw[i] = global_transform.basis.y if is_inside_tree() else Vector3.UP
		var w := wheels[i]
		w.hub_local = _hub(i)
		w.omega = 0.0
		w.slip_ratio = 0.0
		w.slip_angle = 0.0
		w.slip_intensity = 0.0
	_we = idle_rpm / TO_RPM
	rpm = idle_rpm
	_thr = 0.0
	_thr_slow = 0.0
	_locked = false
	_shift_t = 0.0
	_engage = 1.0
	_since_shift = 9.0
	_since_down = 9.0
	_manual_hold = 0.0
	_swap_t = 0.0
	_steer_in = 0.0
	steer_angle = 0.0
	speed = 0.0
	forward_speed = 0.0
	accel_g = Vector3.ZERO
	_v_prev = Vector3.ZERO
	_impact_cool = 0.3
	_fresh = true
	_light_nitro(false)


func _hub(i: int) -> Vector3:
	var s := spec
	if s == null:
		s = _Spec.new()
	var front := i < 2
	var half := (s.track_front if front else s.track_rear) * 0.5
	return Vector3(-half if i % 2 == 0 else half, s.radius_front if front else s.radius_rear,
			-s.wheelbase * 0.5 if front else s.wheelbase * 0.5)


func _build_shape() -> void:
	if spec.boxy:
		_build_box()
		return
	# Lower body: chamfered on every lower edge so it rides over kerbs and seams instead of catching them.
	var hl := spec.length * 0.5
	var hw := spec.width * 0.5
	var c := spec.ground_clearance
	var p := PackedVector3Array()
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			p.append(Vector3(sx * (hw - 0.22), c, sz * (hl - 0.75)))
			p.append(Vector3(sx * hw, c + 0.20, sz * (hl - 0.55)))
			p.append(Vector3(sx * (hw - 0.30), c + 0.22, sz * hl))
			p.append(Vector3(sx * hw, 0.66, sz * (hl - 0.50)))
			p.append(Vector3(sx * (hw - 0.30), 0.62, sz * hl))
			p.append(Vector3(sx * (hw - 0.12), 0.82, sz * (hl - 0.95)))
	_add_hull(p)
	var r := PackedVector3Array()
	for sx: float in [-1.0, 1.0]:
		r.append(Vector3(sx * (hw - 0.20), 0.78, -hl * 0.40))
		r.append(Vector3(sx * (hw - 0.20), 0.78, hl * 0.72))
		r.append(Vector3(sx * (hw - 0.38), spec.height - 0.02, -hl * 0.04))
		r.append(Vector3(sx * (hw - 0.38), spec.height - 0.02, hl * 0.28))
	_add_hull(r)


## Bus, van or truck: upright sides up to the roof, both ends cut away below so that ramps and dips do not catch them.
func _build_box() -> void:
	var hl := spec.length * 0.5
	var hw := spec.width * 0.5
	var c := spec.ground_clearance
	var lip := c + 0.30
	var p := PackedVector3Array()
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			p.append(Vector3(sx * (hw - 0.25), c, sz * spec.wheelbase * 0.42))
			p.append(Vector3(sx * hw, lip, sz * spec.wheelbase * 0.5))
			p.append(Vector3(sx * hw, lip + 0.15, sz * (hl - 0.45)))
			p.append(Vector3(sx * (hw - 0.40), lip + 0.10, sz * hl))
			p.append(Vector3(sx * hw, spec.height - 0.45, sz * (hl - 0.45)))
			p.append(Vector3(sx * (hw - 0.40), spec.height - 0.55, sz * hl))
			p.append(Vector3(sx * (hw - 0.30), spec.height - 0.02, sz * (hl - 0.60)))
	_add_hull(p)


func _add_hull(points: PackedVector3Array) -> void:
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	var cs := CollisionShape3D.new()
	cs.shape = hull
	cs.position.z = spec.body_offset_z
	add_child(cs)


func _physics_process(dt: float) -> void:
	_xf_prev = global_transform
	if _state == null:
		return
	var xf := _state.transform
	var b := xf.basis
	var vel := _state.linear_velocity
	var v := vel * b # body space
	var w := _state.angular_velocity * b
	forward_speed = -v.z
	speed = vel.length()
	var a := (vel - _v_prev) * b / (dt * 9.81)
	if _fresh:
		a = Vector3.ZERO
	_v_prev = vel
	accel_g += (a - accel_g) * minf(1.0, dt * 25.0)

	_check_impacts(dt)

	# --- pedals; with auto gears the brake pedal drives backwards in reverse
	var thr := clampf(throttle, 0.0, 1.0)
	var brk := clampf(brake, 0.0, 1.0)
	var hbk := clampf(handbrake, 0.0, 1.0)
	if controls_locked:
		brk = 1.0
		hbk = 1.0
	elif auto_gears:
		_auto_direction(dt, thr, brk)
		if gear < 0:
			var t := thr
			thr = brk
			brk = t
		elif forward_speed < -1.5 and absf(v.x) < -forward_speed * 0.5:
			# rolling backwards after a spin: the throttle brakes first, as the brake does in the other direction
			brk = maxf(brk, thr)
			thr = 0.0
		_auto_shift(dt, thr, brk, hbk, v.x, w.y)
	if spec.auto_hold and thr < 0.02 and brk < 0.12 and absf(forward_speed) < 0.35 and absf(v.x) < 0.35:
		brk = 0.12 if absf(xf.basis.z.y) < 0.12 else 0.35
	_since_shift += dt
	_since_down += dt
	_manual_hold = maxf(0.0, _manual_hold - dt)
	_thr += (thr - _thr) * minf(1.0, dt / spec.throttle_lag)
	engine_load = _thr
	_step_nitro(dt, thr, brk, hbk, v.x)

	_update_steering(dt, v, w)

	# --- suspension
	var aero := 0.5 * AIR * v.z * v.z
	_suspension(dt, xf, v, w)

	# --- brakes, rolling resistance, ESC
	for i in 4:
		var s := wheels[i].surface
		_tb[i] = brk * (spec.brake_front if i < 2 else spec.brake_rear)
		_th[i] = spec.surface_roll[s] * _n[i] * _rad[i] + (hbk * spec.handbrake_torque if i > 1 else 0.0) + 0.5
	var esc_cut := _stability(dt, v, w, hbk)

	# --- forces known for the whole tick, body space
	var ext := Vector3.ZERO
	var drag := 0.5 * AIR * spec.drag_area * v.length()
	ext -= v * drag
	var down := Vector3(0.0, -aero * (spec.lift_area_front + spec.lift_area_rear), 0.0)
	var lever := spec.wheelbase * 0.5
	var torque := Vector3(aero * (spec.lift_area_rear * (lever - _com.z) - spec.lift_area_front * (lever + _com.z)), 0.0, 0.0)
	for i in 4:
		if _n[i] > 0.0:
			var nf := (_nw[i] * b) * _n[i]
			ext += nf
			torque += _rc[i].cross(nf)
	if nitro_active:
		ext += _nitro_push(b)
	var grav := (_state.total_gravity * b) * mass
	_solve(dt, ext.x + grav.x, ext.z + grav.z, esc_cut, hbk)

	# --- apply the mean tyre force of the substeps
	for i in 4:
		if _n[i] > 0.0:
			var f := _fv[i] * _al[i] + _sv[i] * _as[i]
			ext += f
			torque += _rc[i].cross(f)
	_state.apply_central_force(b * (ext + down))
	_state.apply_torque(b * torque)
	_publish(dt, b)
	_fresh = false


## Burns and refills the bottle. Without the button pressed it only counts: the car drives exactly as without nitro.
func _step_nitro(dt: float, thr: float, brk: float, hbk: float, side: float) -> void:
	_since_hit += dt
	if not nitro:
		_nitro_wait = false
	if not nitro_enabled:
		return
	var level := nitro_level
	var on := nitro and not _nitro_wait and not controls_locked and gear > 0 and forward_speed > -0.5 \
			and thr > 0.3 and brk < 0.05 and hbk < 0.1 and level > (0.0 if nitro_active else spec.nitro_min)
	if on:
		level -= dt / spec.nitro_burn
		if level <= 0.0:
			on = false
			_nitro_wait = true
	elif forward_speed > 8.0 and _since_hit > 3.0:
		var slide := smoothstep(0.12, 0.40, absf(side) / forward_speed)
		level += dt * (smoothstep(8.0, 20.0, forward_speed) / spec.nitro_refill_clean + slide / spec.nitro_refill_slide)
	nitro_level = clampf(level, 0.0, 1.0)
	_light_nitro(on)


func _light_nitro(on: bool) -> void:
	if on != nitro_active:
		nitro_active = on
		nitro_changed.emit(on)


## Body space, along the ground under the car. Nothing in the air.
func _nitro_push(b: Basis) -> Vector3:
	var up := Vector3.ZERO
	for i in wheels.size():
		if wheels[i].grounded:
			up += _nw[i]
	if up.length_squared() < 0.01:
		return Vector3.ZERO
	var n := (up * b).normalized()
	var push := spec.nitro_thrust * clampf(1.0 - forward_speed / spec.nitro_fade_speed, 0.0, 1.0)
	return (Vector3.FORWARD - n * Vector3.FORWARD.dot(n)).normalized() * push


func _suspension(dt: float, xf: Transform3D, v: Vector3, w: Vector3) -> void:
	var b := xf.basis
	for i in 4:
		var ray := _rays[i]
		ray.force_raycast_update()
		var ws := wheels[i]
		var front := i < 2
		if not ray.is_colliding():
			ws.grounded = false
			_z[i] = move_toward(_z[i], -spec.droop_travel, dt * 1.5)
			_n[i] = 0.0
			_fs[i] = 0.0
			_ux[i] = 0.0
			_uy[i] = 0.0
			_fv[i] = Vector3.FORWARD
			_sv[i] = Vector3.RIGHT
			_vf[i] = -v.z
			_vs[i] = v.x
			_nw[i] = b.y
			continue
		var p := ray.get_collision_point()
		var hit_n := ray.get_collision_normal()
		var col := ray.get_collider()
		var id := col.get_instance_id() if col != null else 0
		if id != _col_id[i]:
			_col_id[i] = id
			ws.surface = clampi(int(col.get_meta(&"surface", 0)), 0, 5) if col != null else 0
		var was := ws.grounded and not _fresh
		var nw := hit_n if not was else (_nw[i] + (hit_n - _nw[i]) * 0.3).normalized()
		_nw[i] = nw
		var n := nw * b
		var pl := (p - xf.origin) * b
		# Synthetic roughness: frequency is capped well below the tick rate so it never aliases.
		var amp := spec.surface_bump[ws.surface]
		var z := pl.y
		if amp > 0.0:
			var sp := absf(v.z)
			_phase[i] = fposmod(_phase[i] + dt * TAU * minf(sp * 2.2, 21.0), TAU * 100.0)
			z += amp * minf(1.0, sp * 0.12) * (sin(_phase[i]) + 0.6 * sin(_phase[i] * 0.37 + float(i) * 1.7))
		var rate := clampf((z - _z[i]) / dt, -3.0, 3.0) if not _fresh else 0.0
		_z[i] = z
		var c: float
		if rate > 0.0:
			c = spec.damp_bump_front if front else spec.damp_bump_rear
		else:
			c = spec.damp_rebound_front if front else spec.damp_rebound_rear
		var ar := absf(rate)
		if ar > spec.damp_knee:
			ar = spec.damp_knee + (ar - spec.damp_knee) * spec.damp_high_ratio
		var f := (_load0f + spec.spring_front * z) if front else (_load0r + spec.spring_rear * z)
		f += c * ar * signf(rate)
		if z > spec.bump_travel:
			var over := z - spec.bump_travel
			f += spec.bump_stop * over * (1.0 + over * 25.0)
		_fs[i] = f
		ws.grounded = true
		ws.contact = p
		ws.normal = nw
		# wheel axes in the contact plane
		var st := ws.steer
		var fwd := Vector3(sin(st), 0.0, -cos(st))
		fwd = (fwd - n * fwd.dot(n)).normalized()
		var side := fwd.cross(n)
		var rc := pl - _com
		var vc := v + w.cross(rc)
		_rc[i] = rc
		_fv[i] = fwd
		_sv[i] = side
		_vf[i] = vc.dot(fwd)
		_vs[i] = vc.dot(side)
		_fx[i] = fwd.x
		_fz[i] = fwd.z
		_sx[i] = side.x
		_sz[i] = side.z
		_lf[i] = rc.z * fwd.x - rc.x * fwd.z
		_ls[i] = rc.z * side.x - rc.x * side.z
	var arb := spec.arb_front * (_z[0] - _z[1])
	var arb2 := spec.arb_rear * (_z[2] - _z[3])
	for i in 4:
		if not wheels[i].grounded:
			continue
		var front := i < 2
		var bar := arb if front else arb2
		var ld := maxf(0.0, _fs[i] + (bar if i % 2 == 0 else -bar))
		ld = minf(ld, spec.max_load)
		_n[i] = ld
		var s := wheels[i].surface
		var nom := _load0f if front else _load0r
		var mu := spec.surface_grip[s] * clampf(1.0 - spec.load_sensitivity * (ld / nom - 1.0), 0.6, 1.12)
		if not front:
			mu *= spec.rear_grip
		_mux[i] = mu * spec.mu_long * ld
		_muy[i] = mu * spec.mu_lat * ld
		var pk := spec.surface_peak[s]
		_kx[i] = 1.0 / (spec.relax_long * spec.peak_slip_long * pk)
		_ky[i] = 1.0 / (spec.relax_lat * (spec.peak_slip_lat_front if front else spec.peak_slip_lat_rear) * pk)


## Tyres, wheels, diff, clutch and engine. ex/ez: other body-space forces, for the velocity prediction.
func _solve(dt: float, ex: float, ez: float, esc_cut: float, hbk: float) -> void:
	var h := dt / SUBSTEPS
	var im := 1.0 / mass
	var iyaw := 1.0 / inertia.y
	var om := _om
	var dvx := 0.0
	var dvz := 0.0
	var dr := 0.0
	var pc := spec.shape_c
	var pb := _pb
	var rx := 1.0 / spec.relax_long
	var ry := 1.0 / spec.relax_lat
	var g := _ratio_of(gear)
	var ag := absf(g)
	var ie := spec.engine_inertia
	var idle := idle_rpm / TO_RPM
	var limit := redline / TO_RPM
	var curve := spec.torque_curve
	var top := curve.size() - 2
	var abs_hit := false
	var tc_hit := false
	var use_abs := abs_on and speed > 1.5
	for i in 4:
		_al[i] = 0.0
		_as[i] = 0.0
	if _shift_t > 0.0:
		_shift_t -= dt
		_engage = 0.0
	else:
		_engage = minf(1.0, _engage + dt / 0.07)
	var open := _shift_t > 0.0 or gear == 0 or hbk > 0.3 or controls_locked
	var bite := idle + 7.0 + _thr * spec.launch_rpm / TO_RPM

	for k in SUBSTEPS:
		var fx := ex
		var fz := ez
		var mz := 0.0
		var axle_t := 0.0 # tyre reaction on the driven axle, N m
		var tc_err := 1e9
		for i in 4:
			var r := _rad[i]
			var o := om[i]
			var iw := _iw[i]
			var fl := 0.0
			if _n[i] > 1.0:
				var vf := _vf[i] + dvx * _fx[i] + dvz * _fz[i] + dr * _lf[i]
				var vs := _vs[i] + dvx * _sx[i] + dvz * _sz[i] + dr * _ls[i]
				var wr := o * r
				var vsl := vf - wr
				var vt := maxf(absf(wr), sqrt(vf * vf + vs * vs))
				var den := 1.0 / (1.0 + h * vt * rx)
				var ux := (_ux[i] - h * vsl) * den
				var uy := (_uy[i] - h * vs) / (1.0 + h * vt * ry)
				var kx := _kx[i]
				var ky := _ky[i]
				var px := ux * kx
				var py := uy * ky
				# bristles cannot wind up past the slide at walking pace
				var q := px * px + py * py
				var qm := 1.2 + 3.0 * vt
				if q > qm * qm:
					q = qm / sqrt(q)
					ux *= q
					uy *= q
					px *= q
					py *= q
				_ux[i] = ux
				_uy[i] = uy
				var kd := maxf(0.0, 0.03 - vt * 0.01) # standstill damping
				if kd > 0.0:
					px -= kd * vsl * kx
					py -= kd * vs * ky
				var rho := sqrt(px * px + py * py)
				_rho[i] = rho
				var gain := pb * pc if rho < 0.001 else sin(pc * atan(pb * rho)) / rho
				var sl := _mux[i] * gain
				fl = sl * px
				var fs := _muy[i] * gain * py
				iw += h * r * r * sl * kx * (h * den + kd)
				fx += fl * _fx[i] + fs * _sx[i]
				fz += fl * _fz[i] + fs * _sz[i]
				mz += fl * _lf[i] + fs * _ls[i]
				_al[i] += fl
				_as[i] += fs
				if i > 1:
					axle_t += fl * r
					# slip speed left before the traction limit; less when the tyre is cornering
					var tgt := maxf(spec.tc_slip * vt * (1.0 - 0.6 * minf(1.0, absf(py))), 0.45)
					tc_err = minf(tc_err, tgt + (vsl if g > 0.0 else -vsl))
				# brake torque, ABS holds the target slip using the known tyre reaction
				var tb := _tb[i]
				if use_abs and tb > 0.0:
					var dir := signf(vf)
					var lim := maxf(0.0, -fl * dir * r + spec.abs_gain * (maxf(spec.abs_slip * vt * (1.0 - 0.4 * minf(1.0, absf(py))), 0.2) - vsl * dir))
					if lim < tb:
						if tb - lim > 60.0:
							abs_hit = true
						tb = lim
				_flast[i] = tb + _th[i]
			else:
				_rho[i] = 0.0
				_flast[i] = _tb[i] + _th[i]
			_ief[i] = iw
			o -= h * fl * r / iw
			var bi := h * _flast[i] / iw
			if absf(o) <= bi:
				_flast[i] = bi - absf(o) # brake impulse left to resist the driveline
				o = 0.0
			else:
				o -= bi * signf(o)
				_flast[i] = 0.0
			om[i] = o

		# --- engine
		var we := _we
		var er := we * TO_RPM
		if er > redline:
			_limiting = true
			_limit_t = 0.12
		elif er < redline - spec.limiter_band:
			_limiting = false
		var fi := clampf(er * 0.002, 0.0, float(top) + 0.99)
		var i0 := int(fi)
		var tmax := curve[i0] + (curve[i0 + 1] - curve[i0]) * (fi - float(i0))
		if nitro_active:
			tmax *= spec.nitro_torque
		var fric := spec.engine_friction + spec.engine_friction_rpm * er
		var cmd := 0.0 if _limiting else _thr * esc_cut
		if _shift_t > 0.0:
			cmd = 0.0
		var te := cmd * (tmax + fric) - fric
		if we < idle * 1.02:
			te += clampf((idle - we) * 8.0 + fric, 0.0, spec.idle_torque)
		var wl := om[2]
		var wr2 := om[3]
		var il := 1.0 / _ief[2]
		var ir := 1.0 / _ief[3]
		var win := g * (wl + wr2) * 0.5
		if tc_on and ag > 0.0 and not open and tc_err < 1e8:
			var lim := maxf(-fric, (axle_t * signf(g) + spec.tc_gain * tc_err) / (ag * spec.efficiency))
			if lim < te:
				if te - lim > 25.0:
					tc_hit = true
				te = lim
		# --- clutch: the torque that would close the slip this step, limited by its capacity
		var tax := 0.0
		if open:
			_locked = false
			we += h * te / ie
			if _shift_t > 0.0 and win > idle: # rev match
				we += (win - we) * minf(1.0, h * 45.0)
		else:
			if _locked:
				_locked = win > idle * 1.05
			else:
				_locked = win > idle * 1.1 and (absf(we - win) < 4.0 or _engage < 1.0)
			var cap := spec.clutch_max * _engage if _locked else clampf((we - bite) * spec.clutch_slope, 0.0, spec.clutch_max)
			we += h * te / ie
			var tc := (we - win) / (h * (1.0 / ie + g * g * 0.25 * (il + ir)))
			tc = clampf(tc, -cap, cap)
			we -= h * tc / ie
			tax = tc * g * 0.5 * (spec.efficiency if tc > 0.0 else 1.0)
			wl += h * tax * il
			wr2 += h * tax * ir
		_we = clampf(we, idle * 0.7, limit * 1.15)
		# --- limited-slip diff
		var cape := spec.lsd_preload + absf(tax) * 2.0 * (spec.lsd_power if tax * g > 0.0 else spec.lsd_coast)
		var td := clampf((wl - wr2) / (h * (il + ir)), -cape, cape)
		wl -= h * td * il
		wr2 += h * td * ir
		om[2] = move_toward(wl, 0.0, _flast[2])
		om[3] = move_toward(wr2, 0.0, _flast[3])

		dvx += h * fx * im
		dvz += h * fz * im
		dr += h * mz * iyaw
	for i in 4:
		_al[i] /= SUBSTEPS
		_as[i] /= SUBSTEPS
	_limit_t = maxf(0.0, _limit_t - dt)
	on_limiter = _limit_t > 0.0
	abs_active = abs_hit
	tc_active = tc_hit
	rpm = _we * TO_RPM


func _publish(dt: float, _b: Basis) -> void:
	for i in 4:
		var ws := wheels[i]
		var o := _om[i]
		ws.omega = o
		ws.spin = fposmod(ws.spin + o * dt, TAU * 1000.0)
		ws.load = _n[i]
		var h := ws.hub_local
		h.y = _rad[i] + clampf(_z[i], -spec.droop_travel, spec.bump_travel + 0.05)
		ws.hub_local = h
		if ws.grounded:
			var vf := _vf[i]
			var vs := _vs[i]
			var wr := o * _rad[i]
			var vt := maxf(maxf(absf(wr), absf(vf)), 0.5)
			ws.slip_ratio = (wr - vf) / vt * (1.0 if vf >= -0.5 else -1.0)
			ws.slip_angle = atan2(vs, maxf(absf(vf), 0.5)) if absf(vs) > 0.02 else 0.0
			var slide := sqrt((wr - vf) * (wr - vf) + vs * vs)
			ws.slip_intensity = clampf((_rho[i] - 0.75) / 1.75, 0.0, 1.5) * clampf((slide - 0.3) / 1.2, 0.0, 1.0)
		else:
			ws.slip_ratio = 0.0
			ws.slip_angle = 0.0
			ws.slip_intensity = 0.0


func _update_steering(dt: float, v: Vector3, w: Vector3) -> void:
	var target := clampf(steer, -1.0, 1.0)
	var sp := absf(forward_speed)
	var rate := lerpf(spec.steer_rate, spec.steer_rate_fast, clampf(sp / 60.0, 0.0, 1.0))
	if target * _steer_in < 0.0 or absf(target) < absf(_steer_in):
		rate *= 1.5
	_steer_in = move_toward(_steer_in, target, rate * dt)
	# Full input asks for the angle that puts the front tyres at their peak, no more.
	var lim := minf(spec.steer_max, spec.wheelbase * spec.steer_lat / maxf(sp * sp, 1.0) + spec.steer_grip_angle)
	var beta := 0.0
	if forward_speed > 5.0:
		# direction the front axle travels, + = to the right of the nose
		beta = atan2(v.x - w.y * (spec.wheelbase * 0.5 + _com.z), forward_speed)
	var right := minf(spec.steer_max, lim + maxf(0.0, beta))
	var left := minf(spec.steer_max, lim + maxf(0.0, -beta))
	var angle := _steer_in * (right if _steer_in > 0.0 else left)
	if esc_on and forward_speed > 5.0:
		var body := atan2(v.x, forward_speed)
		var extra := signf(body) * maxf(0.0, absf(body) - 0.06) * spec.countersteer
		angle = clampf(angle + extra * clampf((forward_speed - 5.0) * 0.2, 0.0, 1.0), -spec.steer_max, spec.steer_max)
	steer_angle = move_toward(steer_angle, angle, spec.steer_slew * dt)
	var t := tan(steer_angle)
	var half := spec.track_front * 0.5 * spec.ackermann * t / spec.wheelbase
	wheels[0].steer = atan(t / (1.0 + half))
	wheels[1].steer = atan(t / (1.0 - half))


## Yaw control: brakes single wheels through _tb and returns the engine torque factor.
func _stability(_dt: float, v: Vector3, w: Vector3, hbk: float) -> float:
	esc_active = false
	var vx := forward_speed
	if not esc_on or vx < 6.0 or hbk > 0.1 or gear < 0:
		return 1.0
	var grip := 0.0
	for i in 4:
		if not wheels[i].grounded:
			return 1.0
		grip += spec.surface_grip[wheels[i].surface] * 0.25
	var r := -w.y # + = right
	var ref := vx * tan(steer_angle) / (spec.wheelbase * (1.0 + vx * vx / 1100.0))
	var cap := spec.esc_lat * grip / vx
	ref = clampf(ref, -cap, cap)
	var err := r - ref
	var body := atan2(v.x, vx)
	err -= signf(body) * maxf(0.0, absf(body) - 0.09) * 3.0
	var dead := 0.09 + 0.6 / vx
	var mag := absf(err) - dead
	if mag <= 0.0:
		return 1.0
	esc_active = true
	var t := minf(mag * spec.esc_gain, spec.esc_max)
	var oversteer := absf(r) > absf(ref) or r * ref < 0.0 or absf(body) > 0.12
	var left := err > 0.0
	if oversteer:
		_tb[0 if left else 1] += t
		return clampf(1.0 - mag * 4.0, 0.0, 1.0)
	_tb[2 if left else 3] += t * 0.4
	return clampf(1.0 - mag * 1.5, 0.3, 1.0)


func _ratio_of(g: int) -> float:
	if g > 0:
		return spec.gears[g - 1] * spec.final_drive
	return -spec.reverse_ratio * spec.final_drive if g < 0 else 0.0


func _set_gear(g: int) -> void:
	if g == gear:
		return
	if g < gear:
		_since_down = 0.0
		_shift_t = spec.shift_time_down
	else:
		_shift_t = spec.shift_time_up
	_since_shift = 0.0
	gear = g
	gear_changed.emit(g)


## Brake held at standstill selects reverse, throttle selects first again.
func _auto_direction(dt: float, thr: float, brk: float) -> void:
	if gear >= 0:
		if gear == 0:
			_set_gear(1)
		if speed < 0.6 and brk > 0.2 and thr < 0.05:
			_swap_t += dt
			if _swap_t > 0.3:
				_swap_t = 0.0
				_set_gear(-1)
		else:
			_swap_t = 0.0
	elif thr > 0.05 and forward_speed > -0.6:
		_swap_t = 0.0
		_set_gear(1)


## Engine speed a forward gear needs at the car's true ground speed. Uses the whole velocity, not the wheels
## (they may be locked or spinning) nor its forward part (it vanishes when the car is sideways).
func _ground_rpm(g: int) -> float:
	return speed / _rad[2] * spec.gears[g - 1] * spec.final_drive * TO_RPM


func _auto_shift(dt: float, thr: float, brk: float, hbk: float, side: float, yaw: float) -> void:
	# lifting off keeps the gear for a moment, as a sport automatic does
	_thr_slow += (thr - _thr_slow) * minf(1.0, dt * (8.0 if thr > _thr_slow else 0.8))
	if gear < 1 or _shift_t > 0.0 or _manual_hold > 0.0:
		return
	if hbk > 0.1:
		return
	var now := _ground_rpm(gear)
	# sideways or backwards: keep the gear, except to stop the engine bogging down
	var slide := speed > 3.0 and (forward_speed < 0.0 or absf(side) > maxf(2.0, forward_speed * 0.3))
	var up := lerpf(spec.shift_up_calm, redline - spec.shift_margin, _thr_slow)
	if gear < spec.gears.size() and _since_shift > 0.3:
		var over := now > redline * 1.02 # wrong gear for this speed: always leave it
		var spinning := _rho[2] > 1.6 or _rho[3] > 1.6 or esc_active or slide
		var turning := absf(yaw * forward_speed) > 6.0 and now < redline - spec.shift_margin * 3.0 - 40.0
		var calm := _since_down > 1.2 or now > redline - spec.shift_margin - 80.0
		if over or (brk < 0.05 and ((now > up and not spinning and not turning and calm)
				or (on_limiter and _since_shift > 0.8 and now > redline * 0.55))):
			_set_gear(gear + 1)
			return
	if gear > 1 and _since_shift > (0.18 if brk > 0.3 or thr > 0.9 else 0.4):
		var down := maxf(lerpf(spec.shift_down_calm, spec.shift_down_full, _thr_slow * _thr_slow), spec.shift_down_calm + brk * spec.shift_down_brake)
		if slide:
			down = spec.shift_down_calm
		# may skip gears, so it is in the right one at once after a slide
		var g := gear
		while g > 1 and _ground_rpm(g) < down:
			var after := _ground_rpm(g - 1)
			# 1st only at low speed: a kickdown into it above ~50 km/h just lights up the tyres
			if after > redline * (0.86 if g > 2 else 0.6) or (after > up * 0.86 and brk <= 0.05):
				break
			g -= 1
		if g != gear:
			_set_gear(g)


func _check_impacts(dt: float) -> void:
	_impact_cool -= dt
	var n := _state.get_contact_count()
	if n == 0 or _impact_cool > 0.0:
		return
	var sum := 0.0
	var best := 0.0
	var at := Vector3.ZERO
	for i in n:
		var j := _state.get_contact_impulse(i).length()
		sum += j
		if j >= best:
			best = j
			at = _state.get_contact_collider_position(i)
	var strength := sum / mass
	if strength > 0.7:
		_since_hit = 0.0
		_impact_cool = 0.12
		impact.emit(strength, at)
