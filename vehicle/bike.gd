class_name Bike
extends RigidBody3D
## Sport motorcycle with rider. Same inputs, options, telemetry, methods and signals as Vehicle, with two wheels.
##
## Differences a user of Vehicle has to know:
## - `wheels` has TWO entries: 0 = front, 1 = rear.
## - The body itself leans, so global_transform already contains the lean: a visual child must not add it again,
##   and a camera that should stay level has to take the lean out. The origin stays at ground level.
## - `lean` rad, + = to the right, measured against the horizon. Riding stays within about +-0.85.
## - `wheelie` rad, + = front wheel in the air (wheelie), - = rear wheel in the air (stoppie), 0 with both down.
## - `fallen` bool and signal `fell()`: the bike is down. It ignores all inputs and slides until reset_to().
## - Gear -1 is the rider pushing the bike back at walking pace.
## - `handbrake` works the rear brake alone. `esc_on` limits slides: it eases engine and brakes and adds a limited
##   turning moment (slide_help) that stands for the rider's body work.
##
## How it works: one ray per wheel for the suspension, and the car's tyre model (contact-patch deflection as state)
## solved in SUBSTEPS internal steps against the exact 4x4 mobility of the two contact patches.
## Balance: steering asks for a lean, limited by grip. The roll acceleration towards it is imposed, and the torque this
## takes beyond what tyres and gravity give is the rider's balance, limited by balance_max. The front wheel is then
## turned for the curve that belongs to the present lean, so the player never has to countersteer.

signal gear_changed(gear: int)
## strength = velocity change of the hit in m/s (1 = scrape, 10+ = crash); at = world position.
signal impact(strength: float, at: Vector3)
## The nitro lit (true) or went out (false).
signal nitro_changed(on: bool)
## The rider came off. Emitted once per fall.
signal fell

enum Surface { ASPHALT, KERB, GRAVEL, GRASS, SAND, BARRIER }

const _Wheel := preload("res://vehicle/wheel_state.gd")
const _Spec := preload("res://vehicle/bike_spec.gd")
const SUBSTEPS := 5
const TO_RPM := 30.0 / PI
const AIR := 1.2
const G := 9.81
const RAY_UP := 0.12 ## the ray starts this far above the hub

# --- inputs
var throttle := 0.0
var brake := 0.0
var steer := 0.0 ## -1..1, + = right
var handbrake := 0.0
## Held to burn nitro. Only works while riding forwards on the throttle and off the brakes.
var nitro := false
# --- options
var auto_gears := true
var abs_on := true ## also keeps the rear wheel down under braking
var tc_on := true ## also keeps the front wheel down under power
var esc_on := true
## Holds the bike on its brakes; the throttle still revs the engine (countdown).
var controls_locked := false
## Off in a Time Trial: the button does nothing and the level stands still.
var nitro_enabled := true:
	set(on):
		nitro_enabled = on
		if not on:
			_light_nitro(false)
@export var spec: _Spec
# --- telemetry
var speed := 0.0 ## m/s, never negative
var forward_speed := 0.0 ## m/s, negative when rolling backwards
var rpm := 1200.0
var redline := 9800.0
var idle_rpm := 1200.0
var gear := 1
var engine_load := 0.0
var on_limiter := false
var abs_active := false
var tc_active := false
var esc_active := false
var steer_angle := 0.0
## Body space like the car's, and the body leans: a level 1 g curve at 45 degrees shows as 0.7 in x and 0.7 in y.
var accel_g := Vector3.ZERO
var nitro_level := 1.0
var nitro_active := false
var lean := 0.0
var wheelie := 0.0
var fallen := false
var wheels: Array[_Wheel] = []

# --- per-wheel hot state, order front, rear
var _rays: Array[RayCast3D] = []
var _rest: Array[Vector3] = [] ## hub at static ride height, body space
var _om := PackedFloat64Array()
var _ux := PackedFloat64Array() ## contact patch deflection, m
var _uy := PackedFloat64Array()
var _n := PackedFloat64Array() ## load
var _mux := PackedFloat64Array() ## mu * load
var _muy := PackedFloat64Array()
var _kx := PackedFloat64Array() ## 1 / (relaxation * peak slip)
var _ky := PackedFloat64Array()
var _pk := PackedFloat64Array() ## peak slip factor of the surface
var _tb := PackedFloat64Array() ## pedal brake torque (ABS-controlled)
var _th := PackedFloat64Array() ## rear brake lever + rolling resistance (not ABS-controlled)
var _rad := PackedFloat64Array()
var _iw := PackedFloat64Array()
var _rho := PackedFloat64Array() ## combined normalised slip, 1 = peak
var _flast := PackedFloat64Array()
var _ief := PackedFloat64Array()
var _z := PackedFloat64Array() ## suspension travel, + = bump
var _phase := PackedFloat64Array()
var _nw: Array[Vector3] = [] ## smoothed contact normal, world
var _rc: Array[Vector3] = [] ## contact relative to CG, body space
var _col_id := PackedInt64Array()
# --- contact slots: 0 front forward, 1 front side, 2 rear forward, 3 rear side
var _d: Array[Vector3] = [] ## slot direction, body space
var _arm: Array[Vector3] = [] ## rc x direction
var _v0 := PackedFloat64Array() ## contact velocity at tick start
var _vx := PackedFloat64Array() ## contact velocity during the substeps
var _ex := PackedFloat64Array() ## contact acceleration from everything but the tyres
var _f := PackedFloat64Array() ## tyre force in this substep
var _fsum := PackedFloat64Array()
var _mob := PackedFloat64Array() ## 4x4: contact acceleration per N

var _state: PhysicsDirectBodyState3D
var _com := Vector3.ZERO
var _load0 := PackedFloat64Array([0.0, 0.0])
var _pb := 1.0 ## Pacejka B normalised so the peak is at 1
var _we := 125.0 ## engine rad/s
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
var _nitro_wait := false
var _since_hit := 9.0
var _hit := 0.0 ## speed lost to hits in the last moments
var _grip := 1.0 ## surface grip under the wheels, smoothed
var _trim := 0.0 ## slow steering correction that makes the curve fit the lean exactly, rad
var _slide := 0.0 ## body slip angle, + = sliding to the right
var _pitch_rate := 0.0
var _drive_cap := 1e9 ## N the rear tyre may push before the front lifts
var _mat: PhysicsMaterial


func _init() -> void:
	for i in 2:
		wheels.append(_Wheel.new())
		_nw.append(Vector3.UP)
		_rc.append(Vector3.ZERO)
	for i in 4:
		_d.append(Vector3.ZERO)
		_arm.append(Vector3.ZERO)
	for a: PackedFloat64Array in [_om, _ux, _uy, _n, _mux, _muy, _kx, _ky, _pk, _tb, _th, _rad, _iw, _rho, _flast, _ief, _z, _phase]:
		a.resize(2)
	for a: PackedFloat64Array in [_v0, _vx, _ex, _f, _fsum]:
		a.resize(4)
	_mob.resize(16)
	_col_id.resize(2)


func _ready() -> void:
	add_to_group("vehicle")
	spec = _Spec.new() if spec == null else spec.duplicate() as _Spec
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
	_mat = PhysicsMaterial.new()
	_mat.friction = 0.2
	_mat.bounce = 0.0
	physics_material_override = _mat
	_build_shape()
	var g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	_load0[0] = spec.mass * g * spec.front_weight
	_load0[1] = spec.mass * g * (1.0 - spec.front_weight)
	_pb = tan(PI / (2.0 * spec.shape_c))
	redline = spec.redline_rpm
	idle_rpm = spec.idle_rpm
	for i in 2:
		_rest.append(_hub(i))
		_rad[i] = spec.radius_front if i == 0 else spec.radius_rear
		_iw[i] = spec.wheel_inertia_front if i == 0 else spec.wheel_inertia_rear
		var ray := RayCast3D.new()
		ray.enabled = false # updated by hand, once per tick
		ray.collision_mask = 1
		ray.position = _hub(i) + Vector3(0.0, RAY_UP, 0.0)
		# leaned over, the round tyre reaches a little further than its radius
		ray.target_position = Vector3(0.0, -(RAY_UP + _rad[i] + spec.droop_travel + 0.09), 0.0)
		add_child(ray)
		_rays.append(ray)
	_state = PhysicsServer3D.body_get_direct_state(get_rid())
	_clear_dynamics()


func shift_up() -> void:
	if controls_locked or fallen:
		return
	_manual_hold = 3.0
	if gear < 0:
		if forward_speed > -2.0:
			_set_gear(1)
	elif gear < spec.gears.size():
		_set_gear(gear + 1)


## Refused when it would over-rev the engine. From 1st it selects reverse (manual mode, nearly stopped).
func shift_down() -> void:
	if controls_locked or fallen:
		return
	_manual_hold = 3.0
	if gear > 1:
		if _ground_rpm(gear - 1) < redline * 1.02:
			_set_gear(gear - 1)
	elif gear == 1 and not auto_gears and speed < 2.0:
		_set_gear(-1)


## Puts the bike at rest and upright at t (origin = ground level between the axles) without an interpolation streak.
## Ends a fall.
func reset_to(t: Transform3D) -> void:
	var o := t.orthonormalized()
	# only the heading and the slope along it: on a road tilted sideways a bike still stands plumb
	var back := o.basis.z
	if absf(back.y) < 0.95:
		var right := Vector3(back.z, 0.0, -back.x).normalized()
		o.basis = Basis(right, back.cross(right), back)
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


## Takes the moving bike somewhere else in one step: same speed, lean, gear, revs and tyre state, all turned with it.
## change leads from old to new world coordinates and only turns about the vertical.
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
	for i in 2:
		_nw[i] = change.basis * _nw[i]
		_col_id[i] = 0 # other ground
		wheels[i].contact = change * wheels[i].contact
		wheels[i].normal = change.basis * wheels[i].normal


func _clear_dynamics() -> void:
	for i in 2:
		_om[i] = 0.0
		_ux[i] = 0.0
		_uy[i] = 0.0
		_z[i] = 0.0
		_n[i] = 0.0
		_fsum[i * 2] = 0.0
		_fsum[i * 2 + 1] = 0.0
		_flast[i] = 0.0
		_rho[i] = 0.0
		_col_id[i] = 0 # re-read the surface meta
		_nw[i] = Vector3.UP
		var w := wheels[i]
		w.hub_local = _hub(i)
		w.omega = 0.0
		w.steer = 0.0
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
	_hit = 0.0
	_grip = 1.0
	_slide = 0.0
	_trim = 0.0
	_pitch_rate = 0.0
	lean = 0.0
	wheelie = 0.0
	fallen = false
	if _mat != null:
		_mat.friction = 0.2
	_fresh = true
	_light_nitro(false)


## What is left of a spin that a hit or a landing gave it. Roll and pitch count, turning at walking pace is not in the way.
func _catch(b: Basis, spin: Vector3) -> Vector3:
	var s := spin * b
	var most := spec.kick_max
	return b * Vector3(clampf(s.x, -most, most), clampf(s.y, -most * 1.5, most * 1.5), clampf(s.z, -most, most))


func _hub(i: int) -> Vector3:
	var s := spec
	if s == null:
		s = _Spec.new()
	return Vector3(0.0, s.radius_front if i == 0 else s.radius_rear, -s.wheelbase * 0.5 if i == 0 else s.wheelbase * 0.5)


## Narrow at the bottom so it clears the ground at full lean, ramped at both ends so it rides over kerbs.
func _build_shape() -> void:
	var hl := spec.wheelbase * 0.5 + spec.radius_front - 0.03
	var p := PackedVector3Array()
	for sx: float in [-1.0, 1.0]:
		p.append(Vector3(sx * 0.07, 0.27, -0.28))
		p.append(Vector3(sx * 0.07, 0.27, 0.28))
		p.append(Vector3(sx * 0.18, 0.50, -0.34))
		p.append(Vector3(sx * 0.18, 0.50, 0.34))
		for sz: float in [-1.0, 1.0]:
			p.append(Vector3(sx * 0.05, 0.38, sz * hl))
			p.append(Vector3(sx * 0.06, 0.60, sz * hl))
		p.append(Vector3(sx * 0.28, 0.92, -0.42))
		p.append(Vector3(sx * 0.18, 0.88, 0.60))
	_add_hull(p)
	var r := PackedVector3Array()
	for sx: float in [-1.0, 1.0]:
		r.append(Vector3(sx * 0.18, 0.82, 0.36))
		r.append(Vector3(sx * 0.18, 0.82, -0.05))
		r.append(Vector3(sx * 0.22, 1.18, -0.20))
		r.append(Vector3(sx * 0.22, 1.18, 0.16))
		r.append(Vector3(sx * 0.10, 1.50, -0.28))
		r.append(Vector3(sx * 0.10, 1.50, -0.04))
	_add_hull(r)


func _add_hull(points: PackedVector3Array) -> void:
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	var cs := CollisionShape3D.new()
	cs.shape = hull
	add_child(cs)


func _physics_process(dt: float) -> void:
	_xf_prev = global_transform
	if _state == null:
		return
	var b := _state.transform.basis
	var vel := _state.linear_velocity
	if not fallen and _state.angular_velocity.length_squared() > spec.kick_max * spec.kick_max:
		_state.angular_velocity = _catch(b, _state.angular_velocity)
	var ww := _state.angular_velocity
	var v := vel * b # body space
	var w := ww * b
	# level frame: heading and right on the horizon
	var fh := Vector3(-b.z.x, 0.0, -b.z.z)
	fh = fh.normalized() if fh.length_squared() > 1e-4 else Vector3(b.y.x, 0.0, b.y.z).normalized()
	var rh := fh.cross(Vector3.UP)
	var side := vel.dot(rh)
	forward_speed = -v.z
	speed = vel.length()
	lean = atan2(-b.x.y, b.y.y)
	var lean_v := ww.dot(fh)
	_pitch_rate = ww.dot(rh)
	var a := (vel - _v_prev) * b / (dt * G)
	if _fresh:
		a = Vector3.ZERO
	_v_prev = vel
	accel_g += (a - accel_g) * minf(1.0, dt * 25.0)
	_slide = atan2(side, maxf(absf(forward_speed), 1.0)) if speed > 2.0 else 0.0

	_check_impacts(dt, b)
	_check_fall(b, side)

	# --- pedals; with auto gears the brake pedal pushes backwards in reverse
	var thr := clampf(throttle, 0.0, 1.0)
	var brk := clampf(brake, 0.0, 1.0)
	var hbk := clampf(handbrake, 0.0, 1.0)
	if fallen:
		thr = 0.0
		brk = 0.0
		hbk = 0.0
	elif controls_locked:
		brk = 1.0
		hbk = 1.0
	elif auto_gears:
		_auto_direction(dt, thr, brk)
		if gear < 0:
			var t := thr
			thr = brk
			brk = t
		elif forward_speed < -1.5 and absf(side) < -forward_speed * 0.5:
			# rolling backwards: the throttle brakes first
			brk = maxf(brk, thr)
			thr = 0.0
		_auto_shift(dt, thr, brk, hbk, side, ww.y)
	if gear < 0: # feet on the ground: walking pace only
		thr *= clampf((spec.reverse_speed + forward_speed) * 2.0, 0.0, 0.35)
		if -forward_speed > spec.reverse_speed + 0.3:
			brk = maxf(brk, 0.2)
	if spec.auto_hold and thr < 0.02 and brk < 0.12 and absf(forward_speed) < 0.35 and absf(side) < 0.35 and not fallen:
		brk = 0.12 if absf(b.z.y) < 0.12 else 0.35
	_since_shift += dt
	_since_down += dt
	_manual_hold = maxf(0.0, _manual_hold - dt)
	_thr += (thr - _thr) * minf(1.0, dt / spec.throttle_lag)
	engine_load = _thr
	_step_nitro(dt, thr, brk, hbk, side)

	var target := _update_steering(dt, side, lean_v, ww.y)
	var cut := _stability()
	var hold := 0.0 # share of the slide control in use
	if esc_active:
		hold = clampf((absf(_slide) - 0.10) * 8.0, 0.0, 1.0)
		hbk *= 1.0 - hold

	_suspension(dt, _state.transform, v, w)
	_anti_lift(b, brk, target)
	_tb[0] *= 1.0 - 0.6 * hold
	_tb[1] *= 1.0 - hold
	_th[0] = spec.surface_roll[wheels[0].surface] * _n[0] * _rad[0] + 0.15
	_th[1] = spec.surface_roll[wheels[1].surface] * _n[1] * _rad[1] + 0.15 + hbk * spec.handbrake_torque

	# --- forces known for the whole tick, body space
	var ext := -v * (0.5 * AIR * spec.drag_area * speed)
	var torque := Vector3.ZERO
	var down := false
	var both := true
	for i in 2:
		if _n[i] > 0.0:
			var nf := (_nw[i] * b) * _n[i]
			ext += nf
			torque += _rc[i].cross(nf)
		down = down or wheels[i].grounded
		both = both and wheels[i].grounded
	if nitro_active and down:
		ext += _nitro_push(b)
	if not down and not fallen:
		# the rider keeps it level in the air
		torque.x -= inertia.x * clampf(spec.air_damp * _pitch_rate + spec.air_level * asin(clampf(-b.z.y, -1.0, 1.0)), -spec.air_pitch, spec.air_pitch)
		target = clampf(target, -0.25, 0.25)
		if speed > 5.0:
			torque -= (Vector3.UP * b) * clampf((_slide * 5.0 + ww.y) * 9.0 * inertia.y, -spec.turn_air, spec.turn_air)
	elif esc_on and forward_speed > 5.0 and not fallen:
		if abs_on and wheels[0].grounded and not wheels[1].grounded and wheelie < -spec.nose_free:
			# Landing on the front wheel after a jump or a kick from behind: the rider hangs back until the rear is down again.
			torque.x -= inertia.x * clampf(spec.air_damp * minf(_pitch_rate, 0.0) + spec.air_level * (wheelie + spec.nose_free), -spec.air_pitch, 0.0)
		# The rider's hips and arms keep the nose in line with the travel. Braking pulls beside the centre of mass of a
		# leaned bike and would turn it out of the curve, which a real rider answers without thinking.
		var most_turn := spec.slide_help if both else spec.turn_air # on one wheel over a crest nothing else holds the tail
		var gone := signf(_slide) * maxf(0.0, absf(_slide) - 0.06)
		var err := G * tan(clampf(lean, -1.0, 1.0)) / forward_speed + gone * 4.0 + ww.y # wanted minus present turn rate, + = right
		torque -= (Vector3.UP * b) * clampf(err * 9.0 * inertia.y, -most_turn, most_turn)
	# --- roll: the acceleration that brings the lean to its target
	var roll := 0.0
	if not fallen:
		var rate := lerpf(spec.lean_rate, spec.lean_rate_fast, clampf((speed - 22.0) / 38.0, 0.0, 1.0))
		var want := clampf((target - lean) * spec.lean_gain, -rate, rate)
		var quick := spec.lean_accel * (1.0 - 0.5 * brk) * maxf(_grip, 0.5) # tipping in takes side grip as well
		if not down or absf(lean) > spec.lean_limit or absf(lean_v) > rate * 1.15: # thrown about: catch it
			quick = spec.lean_accel * 3.0
		roll = -clampf((want - lean_v) * spec.lean_damp, -quick, quick) # about +z = to the left
	_prepare(b, ext, torque, roll)
	_solve(dt, cut, hbk)

	# --- apply the mean tyre force of the substeps
	for s in 4:
		var f := _fsum[s]
		ext += _d[s] * f
		torque += _arm[s] * f
	if not fallen:
		var most := spec.balance_max if down else spec.balance_air
		torque.z += clampf(inertia.z * roll - torque.z, -most, most)
	_state.apply_central_force(b * ext)
	_state.apply_torque(b * torque)
	_publish(dt)
	_fresh = false


## Lean the player asks for (returned, rad) and the front wheel angle for the curve of the present lean.
func _update_steering(dt: float, side: float, lean_v: float, yaw_v: float) -> float:
	var input := 0.0 if fallen else clampf(steer, -1.0, 1.0)
	var sp := absf(forward_speed)
	var rate := lerpf(spec.steer_rate, spec.steer_rate_fast, clampf(sp / 60.0, 0.0, 1.0))
	if input * _steer_in < 0.0 or absf(input) < absf(_steer_in):
		rate *= 1.4
	_steer_in = move_toward(_steer_in, input, rate * dt)
	var s := _steer_in * (1.0 - spec.steer_soft + spec.steer_soft * absf(_steer_in))

	# grip under the worse wheel; quick to notice less, slow to trust more
	var g := 1.0
	var seen := false
	for i in 2:
		if wheels[i].grounded:
			g = minf(g, spec.surface_grip[wheels[i].surface])
			seen = true
	if seen:
		_grip += (g - _grip) * minf(1.0, dt * (14.0 if g < _grip else 5.0))
	var use := lerpf(spec.lean_use_loose, spec.lean_use, clampf((_grip - 0.65) / 0.25, 0.0, 1.0))
	# braking takes grip and rear load, so the bike stands up; easing off the brake lets it lean in further
	var stop := 0.0 if gear < 0 else clampf(brake, 0.0, 1.0) * (spec.brake_front / _rad[0] + spec.brake_rear / _rad[1]) / (mass * G * _grip)
	var most := spec.mu_lat * _grip * use * G * (1.0 - spec.brake_stand * minf(stop, 1.0))
	var tight := tan(spec.steer_max) / spec.wheelbase # curvature of the handlebar stop
	var target := clampf(atan(s * minf(most, sp * sp * tight) / G), -spec.lean_limit, spec.lean_limit)

	# --- front wheel, first as an angle on the ground
	var slow := s * tight
	var bend := clampf(G * tan(clampf(lean, -1.1, 1.1)) / maxf(sp * sp, 4.0), -tight, tight)
	bend = lerpf(slow, bend, smoothstep(2.5, 6.0, sp))
	var angle := atan(bend * spec.wheelbase)
	if forward_speed > 3.0:
		# Rolling: aim the tyre from the way the front end really travels, by the slip angle that gives the side force the
		# curve needs. In a slide this countersteers by itself.
		var turn := -yaw_v # + = right
		var ground := side - lean_v * spec.cg_height * cos(lean)
		var beta := atan2(ground + turn * (spec.wheelbase * 0.5 + _com.z), forward_speed)
		var pk := spec.peak_slip_lat * spec.surface_peak[wheels[0].surface]
		var gone := signf(_slide) * maxf(0.0, absf(_slide) - 0.07) # nose out of line with the travel: turn it back
		var miss := bend * forward_speed - turn + gone * 4.0
		if absf(_slide) < 0.10:
			_trim = clampf(_trim + miss * 0.08 * dt, -0.02, 0.02)
		if absf(lean) < 0.08: # going straight: forget the last curve
			_trim *= maxf(0.0, 1.0 - 6.0 * dt)
		var aim := beta
		if _n[0] > 50.0:
			# the curve, plus holding against a road that is tilted sideways
			var force := mass * G * 0.5 * (tan(clampf(lean, -1.0, 1.0)) + (_state.transform.basis * _d[1]).y)
			# braking and drive pull beside the centre of mass of a leaned bike and try to turn it
			force -= (_fsum[0] + _fsum[2]) * spec.cg_height * sin(lean) / spec.wheelbase
			force += miss * spec.yaw_gain * inertia.y / (spec.wheelbase * 0.5)
			var part := clampf(force / _muy[0], -0.92, 0.92)
			aim += clampf(part / _side_gain(0), -1.0, 1.0) * pk + _trim
		angle = lerpf(clampf(angle, beta - pk * 1.1 - 0.5 / forward_speed, beta + pk * 1.1 + 0.5 / forward_speed), aim, smoothstep(4.0, 9.0, forward_speed))
	angle = clampf(atan(tan(clampf(angle, -1.0, 1.0)) / maxf(cos(lean), 0.5)), -0.62, 0.62)
	steer_angle = move_toward(steer_angle, angle, 5.0 * dt)
	wheels[0].steer = steer_angle
	return target


## Tyre force per unit of normalised slip, falling as the tyre is used more.
func _side_gain(i: int) -> float:
	var rho := _rho[i]
	return _pb * spec.shape_c if rho < 0.001 else sin(spec.shape_c * atan(_pb * rho)) / rho


## Slide control. Returns the engine torque factor.
func _stability() -> float:
	esc_active = false
	if not esc_on or forward_speed < 6.0 or gear < 0 or fallen:
		return 1.0
	var over := absf(_slide) - 0.10
	if over <= 0.0:
		return 1.0
	esc_active = true
	return clampf(1.0 - over * 5.0, 0.0, 1.0)


## How far a wheel is off the ground, and the drive and brake force that just balance on the other one.
func _anti_lift(b: Basis, brk: float, target: float) -> void:
	var f := wheels[0].grounded
	var r := wheels[1].grounded
	if f == r or fallen:
		wheelie = move_toward(wheelie, 0.0, 0.05) if f == r else 0.0
	else:
		wheelie = asin(clampf(-b.z.dot(_nw[1 if r else 0]), -1.0, 1.0))
		wheelie = maxf(wheelie, 0.0) if r else minf(wheelie, 0.0)
	var h := maxf(-(_rc[1].y if r else _rc[0].y), 0.35)
	var weight := mass * G * maxf(b.y.y, 0.3)
	# damping only counts once the wheel is nearly unloaded, so plain fork dive is left alone
	var lift := 0.0 if tc_on else spec.wheelie_free
	var light := 1.0 - clampf(_n[0] / (_load0[0] * 0.35), 0.0, 1.0)
	_drive_cap = maxf(0.0, weight * (spec.wheelbase * 0.5 - _com.z) / h * 0.99
			- 15000.0 * (maxf(wheelie, 0.0) - lift) - (5000.0 * light * maxf(_pitch_rate, 0.0) if tc_on or wheelie > lift * 0.5 else 0.0))
	lift = 0.0 if abs_on else spec.stoppie_free
	light = 1.0 - clampf(_n[1] / (_load0[1] * 0.35), 0.0, 1.0)
	var stop_cap := maxf(0.0, weight * (spec.wheelbase * 0.5 + _com.z) / h * 0.99
			- 15000.0 * (maxf(-wheelie, 0.0) - lift) - (5000.0 * light * maxf(-_pitch_rate, 0.0) if abs_on or -wheelie > lift * 0.5 else 0.0))
	_tb[0] = minf(brk * spec.brake_front, stop_cap * _rad[0]) if forward_speed > 1.0 else brk * spec.brake_front
	_tb[1] = brk * spec.brake_rear
	if abs_on and forward_speed > 1.5: # cornering ABS: leaned over, only the grip the curve leaves is there for braking
		for i in 2:
			var used := minf(tan(clampf(maxf(absf(lean), absf(target)), 0.0, 1.0)) / (spec.mu_lat * maxf(_grip, 0.3)), 0.96)
			var share := sqrt(1.0 - used * used) if i == 0 else 1.0 - used # the light rear tyre keeps the bike in line
			_tb[i] = minf(_tb[i], _mux[i] * _rad[i] * share)


func _suspension(dt: float, xf: Transform3D, v: Vector3, w: Vector3) -> void:
	var b := xf.basis
	for i in 2:
		var ray := _rays[i]
		ray.force_raycast_update()
		var ws := wheels[i]
		var front := i == 0
		var hit := ray.is_colliding() and b.y.y > 0.36
		var rad := _rad[i]
		var crown := spec.tyre_round_front if front else spec.tyre_round_rear
		var hub := _rest[i]
		var z := 0.0
		var nw := Vector3.UP
		var n := Vector3.UP
		var rim := Vector3.UP
		if hit:
			if ray.get_collision_normal().y < 0.5:
				# Leaned over, the ray met a wall or the side of a kerb. The ground is what lies straight below the hub.
				var aim := ray.target_position
				ray.target_position = (Vector3.DOWN * b) * (RAY_UP + rad + spec.droop_travel)
				ray.force_raycast_update()
				ray.target_position = aim
				hit = ray.is_colliding() and ray.get_collision_normal().y >= 0.5
		if hit:
			var col := ray.get_collider()
			var id := col.get_instance_id() if col != null else 0
			if id != _col_id[i]:
				_col_id[i] = id
				ws.surface = clampi(int(col.get_meta(&"surface", 0)), 0, 5) if col != null else 0
			var hn := ray.get_collision_normal()
			nw = hn if not ws.grounded or _fresh else (_nw[i] + (hn - _nw[i]) * 0.3).normalized()
			n = nw * b
			# height of the hub over the contact plane, and the lowest point of a round tyre on it
			var p := (ray.get_collision_point() - xf.origin) * b
			rim = Vector3(0.0, n.y, n.z).normalized()
			z = ((rad - crown) * n.dot(rim) + crown + n.dot(p - hub)) / maxf(n.y, 0.35)
			hit = z > -spec.droop_travel
		if not hit:
			ws.grounded = false
			_z[i] = move_toward(_z[i], -spec.droop_travel, dt * 1.5)
			_n[i] = 0.0
			_ux[i] = 0.0
			_uy[i] = 0.0
			_rho[i] = 0.0
			_nw[i] = Vector3.UP
			continue
		_nw[i] = nw
		# Synthetic roughness: frequency is capped well below the tick rate so it never aliases.
		var amp := spec.surface_bump[ws.surface]
		if amp > 0.0:
			var sp := absf(v.z)
			_phase[i] = fposmod(_phase[i] + dt * TAU * minf(sp * 2.0, 17.0), TAU * 100.0)
			z += amp * minf(1.0, sp * 0.12) * (sin(_phase[i]) + 0.6 * sin(_phase[i] * 0.37 + float(i) * 1.7))
		if not _fresh:
			z = minf(z, _z[i] + spec.climb_rate * dt)
		z = minf(z, spec.bump_travel + 0.06)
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
		var f := _load0[i] + (spec.spring_front if front else spec.spring_rear) * z + c * ar * signf(rate)
		if z > spec.bump_travel:
			f += spec.bump_stop * (z - spec.bump_travel)
		var ld := clampf(f, 0.0, 12000.0)
		_n[i] = ld
		var rc := hub + Vector3(0.0, z, 0.0) - rim * (rad - crown) - n * crown - _com
		ws.grounded = true
		ws.normal = nw
		ws.contact = xf * (rc + _com)
		_rc[i] = rc
		# wheel axes in the contact plane
		var fwd := Vector3(sin(ws.steer), 0.0, -cos(ws.steer))
		fwd = (fwd - n * fwd.dot(n)).normalized()
		var right := fwd.cross(n)
		var vc := v + w.cross(rc)
		_d[i * 2] = fwd
		_d[i * 2 + 1] = right
		_v0[i * 2] = vc.dot(fwd)
		_v0[i * 2 + 1] = vc.dot(right)
		var mu := spec.surface_grip[ws.surface] * clampf(1.0 - spec.load_sensitivity * (ld / _load0[i] - 1.0), 0.6, 1.10)
		if not front:
			mu *= spec.rear_grip
		_mux[i] = mu * spec.mu_long * ld
		_muy[i] = mu * spec.mu_lat * ld
		var pk := spec.surface_peak[ws.surface]
		_pk[i] = pk
		_kx[i] = 1.0 / (spec.relax_long * spec.peak_slip_long * pk)
		_ky[i] = 1.0 / (spec.relax_lat * spec.peak_slip_lat * pk)


## Mobility of the contact patches. Roll is left out: its acceleration is imposed, so it only enters through _ex.
func _prepare(b: Basis, ext: Vector3, torque: Vector3, roll: float) -> void:
	var im := 1.0 / mass
	var ix := 1.0 / inertia.x
	var iy := 1.0 / inertia.y
	var iz := 1.0 / inertia.z if fallen else 0.0
	var acc := ext * im + _state.total_gravity * b
	var spin := Vector3(torque.x * ix, torque.y * iy, torque.z * iz if fallen else roll)
	for s in 4:
		var i := s >> 1
		if not wheels[i].grounded:
			_d[s] = Vector3.ZERO
			_arm[s] = Vector3.ZERO
			_v0[s] = 0.0
			_ex[s] = 0.0
		else:
			_arm[s] = _rc[i].cross(_d[s])
			_ex[s] = _d[s].dot(acc) + _arm[s].dot(spin)
		_vx[s] = _v0[s]
		_fsum[s] = 0.0
	for j in 4:
		var dj := _d[j]
		var aj := _arm[j]
		for k in range(j, 4):
			var ak := _arm[k]
			var m := dj.dot(_d[k]) * im + aj.x * ak.x * ix + aj.y * ak.y * iy + aj.z * ak.z * iz
			_mob[j * 4 + k] = m
			_mob[k * 4 + j] = m


## Tyres, wheels, clutch and engine.
func _solve(dt: float, cut: float, hbk: float) -> void:
	var h := dt / SUBSTEPS
	var om := _om
	var vx := _vx
	var ff := _f
	var mob := _mob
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
	var rr := _rad[1]
	if _shift_t > 0.0:
		_shift_t -= dt
		_engage = 0.0
	else:
		_engage = minf(1.0, _engage + dt / 0.06)
	var open := _shift_t > 0.0 or gear == 0 or hbk > 0.3 or controls_locked or fallen
	var bite := idle + 12.0 + _thr * spec.launch_rpm / TO_RPM

	for k in SUBSTEPS:
		var axle_t := 0.0 # tyre reaction on the rear wheel, N m
		var tc_err := 1e9
		for i in 2:
			var r := _rad[i]
			var o := om[i]
			var iw := _iw[i]
			var fl := 0.0
			var fs := 0.0
			if _n[i] > 1.0:
				var pk := _pk[i]
				var vf := vx[i * 2]
				var vs := vx[i * 2 + 1]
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
				fs = _muy[i] * gain * py
				iw += h * r * r * sl * kx * (h * den + kd)
				if i == 1:
					axle_t = fl * r
					# slip speed left before the traction limit; less when the tyre is cornering
					var tgt := maxf(spec.tc_slip * pk * vt * (1.0 - 0.6 * minf(1.0, absf(py))), 0.35)
					tc_err = tgt + (vsl if g > 0.0 else -vsl)
				# brake torque, ABS holds the target slip using the known tyre reaction
				var tb := _tb[i]
				if use_abs and tb > 0.0:
					var dir := signf(vf)
					var lim := maxf(0.0, -fl * dir * r + 260.0 * (maxf(spec.abs_slip * pk * vt * (1.0 - 0.4 * minf(1.0, absf(py))), 0.2) - vsl * dir))
					if lim < tb:
						if tb - lim > 20.0:
							abs_hit = true
						tb = lim
				_flast[i] = tb + _th[i]
			else:
				_rho[i] = 0.0
				_flast[i] = _tb[i] + _th[i]
			ff[i * 2] = fl
			ff[i * 2 + 1] = fs
			_fsum[i * 2] += fl
			_fsum[i * 2 + 1] += fs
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
		elif er < redline - 150.0:
			_limiting = false
		var fi := clampf(er * 0.002, 0.0, float(top) + 0.99)
		var i0 := int(fi)
		var tmax := curve[i0] + (curve[i0 + 1] - curve[i0]) * (fi - float(i0))
		if nitro_active:
			tmax *= spec.nitro_torque
		var fric := spec.engine_friction + spec.engine_friction_rpm * er
		var cmd := 0.0 if _limiting or _shift_t > 0.0 else _thr * cut
		var te := cmd * (tmax + fric) - fric
		if we < idle * 1.02:
			te += clampf((idle - we) * 1.0 + fric, 0.0, 40.0)
		var wl := om[1]
		var il := 1.0 / _ief[1]
		var win := g * wl
		if ag > 0.0 and not open and _n[1] > 1.0:
			var lim := _drive_cap * rr / (ag * spec.efficiency)
			if tc_on:
				lim = minf(lim, (axle_t * signf(g) + 700.0 * tc_err) / (ag * spec.efficiency))
			lim = maxf(lim, -fric)
			if lim < te:
				if te - lim > 6.0 and tc_on:
					tc_hit = true
				te = lim
		# --- clutch: the torque that would close the slip this step, limited by its capacity
		if open:
			_locked = false
			we += h * te / ie
			if _shift_t > 0.0 and win > idle: # rev match
				we += (win - we) * minf(1.0, h * 45.0)
		else:
			if _locked:
				_locked = win > idle * 1.05
			else:
				_locked = win > idle * 1.1 and (absf(we - win) < 6.0 or _engage < 1.0)
			var cap := spec.clutch_max * _engage if _locked else clampf((we - bite) * spec.clutch_slope, 0.0, spec.clutch_max)
			if not _locked: # the hand on the clutch keeps the front down as well
				cap = minf(cap, maxf(0.0, _drive_cap * rr / (ag * spec.efficiency)))
			we += h * te / ie
			var tc := (we - win) / (h * (1.0 / ie + g * g * il))
			tc = clampf(tc, -cap, cap)
			we -= h * tc / ie
			wl += h * tc * g * (spec.efficiency if tc > 0.0 else 1.0) * il
		_we = clampf(we, idle * 0.7, limit * 1.15)
		om[1] = move_toward(wl, 0.0, _flast[1])

		for s in 4:
			var m := s * 4
			vx[s] += h * (_ex[s] + mob[m] * ff[0] + mob[m + 1] * ff[1] + mob[m + 2] * ff[2] + mob[m + 3] * ff[3])
	for s in 4:
		_fsum[s] /= SUBSTEPS
	_limit_t = maxf(0.0, _limit_t - dt)
	on_limiter = _limit_t > 0.0
	abs_active = abs_hit
	tc_active = tc_hit
	rpm = _we * TO_RPM


func _publish(dt: float) -> void:
	for i in 2:
		var ws := wheels[i]
		var o := _om[i]
		ws.omega = o
		ws.spin = fposmod(ws.spin + o * dt, TAU * 1000.0)
		ws.load = _n[i]
		var hub := _rest[i]
		hub.y += clampf(_z[i], -spec.droop_travel, spec.bump_travel + 0.05)
		ws.hub_local = hub
		if ws.grounded:
			var vf := _v0[i * 2]
			var vs := _v0[i * 2 + 1]
			var wr := o * _rad[i]
			var vt := maxf(maxf(absf(wr), absf(vf)), 0.5)
			ws.slip_ratio = (wr - vf) / vt * (1.0 if vf >= -0.5 else -1.0)
			ws.slip_angle = atan2(vs, maxf(absf(vf), 0.5)) if absf(vs) > 0.02 else 0.0
			var gone := sqrt((wr - vf) * (wr - vf) + vs * vs)
			ws.slip_intensity = clampf((_rho[i] - 0.75) / 1.75, 0.0, 1.5) * clampf((gone - 0.3) / 1.2, 0.0, 1.0)
		else:
			ws.slip_ratio = 0.0
			ws.slip_angle = 0.0
			ws.slip_intensity = 0.0


## Burns and refills the bottle, by the same rules as the car.
func _step_nitro(dt: float, thr: float, brk: float, hbk: float, side: float) -> void:
	_since_hit += dt
	if not nitro:
		_nitro_wait = false
	if not nitro_enabled:
		return
	var level := nitro_level
	var on := nitro and not _nitro_wait and not controls_locked and not fallen and gear > 0 and forward_speed > -0.5 \
			and thr > 0.3 and brk < 0.05 and hbk < 0.1 and level > (0.0 if nitro_active else spec.nitro_min)
	if on:
		level -= dt / spec.nitro_burn
		if level <= 0.0:
			on = false
			_nitro_wait = true
	elif forward_speed > 8.0 and _since_hit > 3.0 and not fallen:
		var slide := smoothstep(0.12, 0.40, absf(side) / forward_speed)
		level += dt * (smoothstep(8.0, 20.0, forward_speed) / spec.nitro_refill_clean + slide / spec.nitro_refill_slide)
	nitro_level = clampf(level, 0.0, 1.0)
	_light_nitro(on)


func _light_nitro(on: bool) -> void:
	if on != nitro_active:
		nitro_active = on
		nitro_changed.emit(on)


## Body space, along the ground under the bike.
func _nitro_push(b: Basis) -> Vector3:
	var n := (_nw[1] if wheels[1].grounded else _nw[0]) * b
	var push := spec.nitro_thrust * clampf(1.0 - forward_speed / spec.nitro_fade_speed, 0.0, 1.0)
	return (Vector3.FORWARD - n * Vector3.FORWARD.dot(n)).normalized() * push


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


## Engine speed a forward gear needs at the bike's true ground speed.
func _ground_rpm(g: int) -> float:
	return speed / _rad[1] * spec.gears[g - 1] * spec.final_drive * TO_RPM


func _auto_shift(dt: float, thr: float, brk: float, hbk: float, side: float, yaw: float) -> void:
	# lifting off keeps the gear for a moment
	_thr_slow += (thr - _thr_slow) * minf(1.0, dt * (8.0 if thr > _thr_slow else 0.8))
	if gear < 1 or _shift_t > 0.0 or _manual_hold > 0.0 or hbk > 0.1:
		return
	var now := _ground_rpm(gear)
	# sideways or backwards: keep the gear, except to stop the engine bogging down
	var slide := speed > 3.0 and (forward_speed < 0.0 or absf(side) > maxf(2.0, forward_speed * 0.3))
	var up := lerpf(4000.0, redline - 300.0, _thr_slow)
	if gear < spec.gears.size() and _since_shift > 0.3:
		var over := now > redline * 1.02
		var spinning := _rho[1] > 1.6 or esc_active or slide
		var turning := absf(yaw * forward_speed) > 5.0 and now < redline - 1000.0
		var calm := _since_down > 1.2 or now > redline - 400.0
		if over or (brk < 0.05 and ((now > up and not spinning and not turning and calm and wheelie < 0.1)
				or (on_limiter and _since_shift > 0.8 and now > redline * 0.55))):
			_set_gear(gear + 1)
			return
	if gear > 1 and _since_shift > (0.18 if brk > 0.3 or thr > 0.9 else 0.4):
		var down := maxf(lerpf(2300.0, 6200.0, _thr_slow * _thr_slow), 2300.0 + brk * 2700.0)
		if slide:
			down = 2300.0
		var g := gear
		while g > 1 and _ground_rpm(g) < down:
			var after := _ground_rpm(g - 1)
			if after > redline * (0.86 if g > 2 else 0.65) or (after > up * 0.86 and brk <= 0.05):
				break
			g -= 1
		if g != gear:
			_set_gear(g)


func _check_impacts(dt: float, b: Basis) -> void:
	_impact_cool -= dt
	_hit *= maxf(0.0, 1.0 - dt * 14.0)
	var n := _state.get_contact_count()
	if n == 0 or _fresh:
		return
	var sum := 0.0
	var best := 0.0
	var at := Vector3.ZERO
	for i in n:
		var imp := _state.get_contact_impulse(i)
		var j := imp.length()
		sum += j
		# a hard landing on the belly counts less than a wall
		var along := imp.dot(b.y)
		_hit += ((imp - b.y * along).length() + 0.4 * absf(along)) / mass
		if j >= best:
			best = j
			at = _state.get_contact_collider_position(i)
	var strength := sum / mass
	if strength > 0.7 and _impact_cool <= 0.0:
		_since_hit = 0.0
		_impact_cool = 0.12
		impact.emit(strength, at)


func _check_fall(b: Basis, side: float) -> void:
	if fallen or _fresh:
		return
	if _hit > spec.fall_impact or absf(lean) > spec.fall_lean or absf(b.z.y) > sin(spec.fall_pitch) or b.y.y < 0.0 \
			or ((wheels[0].grounded or wheels[1].grounded) and Vector2(side, forward_speed).length() > 8.0 and absf(atan2(side, forward_speed)) > spec.fall_slide):
		fallen = true
		_mat.friction = 0.45
		_light_nitro(false)
		# no rider holds it any more: tip it over to the side it leans or slides to
		var tip := signf(lean) if absf(lean) > 0.03 else (signf(side) if absf(side) > 0.2 else 1.0)
		_state.angular_velocity += -b.z * (tip * 1.6)
		fell.emit()
