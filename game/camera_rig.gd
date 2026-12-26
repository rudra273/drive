extends Camera3D
## Player and showroom cameras. Runs per rendered frame on the interpolated car transform.

enum View { CHASE, FAR, HOOD, COCKPIT }
const NAMES := ["Chase", "Far chase", "Hood", "Cockpit"]

var car: RigidBody3D
var visual: Node3D
var view := View.CHASE
var showroom := false
var look_back := false
## Horizontal share of the frame covered by menus on the left, so the car stays in the open part.
var ui_shift := 0.0
## Off holds the camera still for players who get motion sick: no shake, no sway, less widening at speed.
var shake_on := true

var _yaw := 0.0
var _dist := 5.4
var _lift := 0.0
var _side := 0.0
var _pull := 1.0
var _shake := 0.0
var _rough := 0.0
var _t := 0.0
var _g := Vector3.ZERO
var _head := Vector3.ZERO
var _head_v := Vector3.ZERO
var _hood_local := Transform3D(Basis.IDENTITY, Vector3(0, 1.0, -0.6))
var _eye_local := Transform3D(Basis.IDENTITY, Vector3(-0.36, 1.05, 0.25))
var _ray := PhysicsRayQueryParameters3D.new()
var _shot := 0
var _shot_t := 0.0
var _noise := FastNoiseLite.new()

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 100
	far = 12000.0 # the coast needs it: World.CAMERA_FAR
	_noise.frequency = 1.0
	_noise.fractal_octaves = 2

func setup(c: RigidBody3D, v: Node3D) -> void:
	car = c
	visual = v
	var inv := v.global_transform.affine_inverse()
	var hood := v.get("hood_eye") as Node3D
	var eye := v.get("cockpit_eye") as Node3D
	if hood:
		_hood_local = (inv * hood.global_transform).orthonormalized()
	if eye:
		_eye_local = (inv * eye.global_transform).orthonormalized()
	_ray.exclude = [c.get_rid()]
	_ray.collision_mask = 1
	snap()

func snap() -> void:
	if car:
		var f := -car.global_basis.z
		_yaw = atan2(-f.x, -f.z)
	_dist = 5.4
	_pull = 1.0
	_side = 0.0
	_head = Vector3.ZERO
	_head_v = Vector3.ZERO

func cycle() -> int:
	view = ((view + 1) % View.size()) as View
	snap()
	return view

func kick(strength: float) -> void:
	_shake = minf(_shake + strength, 1.0)

func set_roughness(r: float) -> void:
	_rough = r

func _process(delta: float) -> void:
	if car == null:
		return
	var dt := minf(delta, 0.1)
	_t += dt
	var xf := car.get_global_transform_interpolated()
	if showroom:
		_showroom(xf, dt)
		return
	h_offset = 0.0
	_shake = maxf(0.0, _shake - dt * 2.2)
	var speed: float = absf(car.speed)
	if view == View.CHASE or view == View.FAR:
		_chase(xf, speed, dt)
	else:
		_onboard(xf, speed, dt)

func _jitter(amount: float, rate: float) -> Vector3:
	if not shake_on:
		return Vector3.ZERO
	return Vector3(_noise.get_noise_2d(_t * rate, 0.0), _noise.get_noise_2d(_t * rate, 40.0), _noise.get_noise_2d(_t * rate, 80.0)) * amount

func _chase(xf: Transform3D, speed: float, dt: float) -> void:
	near = 0.2
	var fwd := -xf.basis.z
	var heading := atan2(-fwd.x, -fwd.z)
	var vel := car.linear_velocity
	# Follow partly where the car is going, so slides show the car's flank.
	if speed > 6.0 and vel.dot(fwd) > 0.0:
		var course := atan2(-vel.x, -vel.z)
		heading += clampf(wrapf(course - heading, -PI, PI), -0.6, 0.6) * 0.45 * smoothstep(6.0, 18.0, speed)
	_yaw = lerp_angle(_yaw, heading, 1.0 - exp(-dt * lerpf(4.5, 8.5, smoothstep(0.0, 40.0, speed))))
	var far_view := view == View.FAR
	var want := (7.6 if far_view else 5.3) + speed * 0.010 + clampf(-car.accel_g.z, -1.2, 1.2) * 0.28
	_dist = lerpf(_dist, want, 1.0 - exp(-dt * 4.0))
	var height := 2.35 if far_view else 1.62
	var yaw := _yaw + (PI if look_back else 0.0)
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(back.z, 0.0, -back.x)
	_side = lerpf(_side, clampf(car.steer_angle * 2.2, -1.0, 1.0) * smoothstep(3.0, 20.0, speed), 1.0 - exp(-dt * 2.6))
	var anchor := xf.origin + Vector3.UP * 1.05
	var pos := anchor + back * _dist + Vector3.UP * (height - 1.05) - right * _side * 0.35
	var space := car.get_world_3d().direct_space_state
	_ray.from = anchor
	_ray.to = pos + back * 0.3
	var hit := space.intersect_ray(_ray)
	var limit := 1.0
	if hit:
		limit = clampf((anchor.distance_to(hit.position) - 0.35) / _dist, 0.25, 1.0)
	_pull = minf(limit, lerpf(_pull, limit, 1.0 - exp(-dt * 3.0)))
	pos = anchor.lerp(pos, _pull)
	_ray.from = pos + Vector3.UP * 2.0
	_ray.to = pos - Vector3.UP * 1.2
	hit = space.intersect_ray(_ray)
	var need := 0.0
	if hit:
		need = maxf(0.0, hit.position.y + 0.55 - pos.y)
	_lift = maxf(need, lerpf(_lift, need, 1.0 - exp(-dt * 4.0)))
	pos.y += _lift
	var buzz := 0.006 * smoothstep(25.0, 80.0, speed) + 0.022 * _rough * smoothstep(3.0, 20.0, speed) + 0.16 * _shake * _shake
	# Slow sway, like a camera car working to keep up. A few centimetres at most.
	pos += _jitter(buzz, 22.0) + _jitter(0.045 * smoothstep(22.0, 75.0, speed), 1.3)
	var aim := anchor - back * (3.0 if not look_back else 0.5) + Vector3.UP * (0.12 if not far_view else -0.1) + right * _side * 1.5
	global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(aim, Vector3.UP.rotated(back, -_side * 0.018))
	fov = lerpf(fov, lerpf(46.0, 67.0 if shake_on else 60.0, smoothstep(5.0, 75.0, speed)), 1.0 - exp(-dt * 3.0))

func _onboard(xf: Transform3D, speed: float, dt: float) -> void:
	var cockpit := view == View.COCKPIT
	near = 0.05 if cockpit else 0.1
	# Damped head on a spring, pushed by g-forces.
	_g = _g.lerp(car.accel_g.limit_length(3.0), 1.0 - exp(-dt * 12.0))
	var target := Vector3(-_g.x * 0.018, -absf(_g.y) * 0.002, -_g.z * 0.022) if cockpit else Vector3.ZERO
	var steps := maxi(1, int(ceil(dt / 0.012)))
	var h := dt / steps
	for i in steps:
		_head_v += ((target - _head) * 130.0 - _head_v * 17.0) * h
		_head += _head_v * h
	_side = lerpf(_side, clampf(car.steer_angle * 0.9, -0.28, 0.28) * smoothstep(2.0, 12.0, speed), 1.0 - exp(-dt * 3.5))
	var local := _eye_local if cockpit else _hood_local
	var buzz := 0.0012 * smoothstep(20.0, 80.0, speed) + 0.005 * _rough * smoothstep(3.0, 20.0, speed) + 0.03 * _shake * _shake
	var out := xf * local
	out.origin += xf.basis * (_head + _jitter(buzz, 26.0))
	var turn := -_side * (1.0 if cockpit else 0.35) + (PI if look_back else 0.0)
	out.basis = out.basis * Basis(Vector3.UP, turn) * Basis(Vector3.FORWARD, _g.x * (0.012 if cockpit else 0.0)) * Basis(Vector3.RIGHT, -_g.z * 0.006)
	global_transform = out.orthonormalized()
	fov = lerpf(fov, lerpf(52.0, 60.0, smoothstep(5.0, 75.0, speed)), 1.0 - exp(-dt * 3.0))

## Slow tracking shots around the parked car: start angle, sweep, distance, height, look height, fov.
const SHOTS := [
	[-2.50, 0.34, 6.6, 1.05, 0.36, 34.0], [-0.72, -0.30, 6.4, 1.35, 0.36, 34.0],
	[-2.15, 0.24, 5.6, 0.62, 0.42, 38.0], [2.55, 0.28, 7.4, 2.1, 0.30, 32.0]]
const SHOT_TIME := 13.0

func _showroom(xf: Transform3D, dt: float) -> void:
	near = 0.1
	_shot_t += dt
	if _shot_t > SHOT_TIME:
		_shot_t = 0.0
		_shot = (_shot + 1) % SHOTS.size()
	var s: Array = SHOTS[_shot]
	var k := _shot_t / SHOT_TIME
	var a: float = s[0] + s[1] * (k - 0.5) + atan2(-xf.basis.z.x, -xf.basis.z.z)
	var at := xf.origin + Vector3.UP * float(s[4])
	var pos := xf.origin + Vector3(sin(a), 0, cos(a)) * float(s[2]) + Vector3.UP * (float(s[3]) + 0.12 * k)
	_ray.from = pos + Vector3.UP * 2.5
	_ray.to = pos - Vector3.UP
	var hit := car.get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit:
		pos.y = maxf(pos.y, hit.position.y + 0.4)
	global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(at)
	fov = s[5]
	var half := tan(deg_to_rad(fov) * 0.5) * float(s[2]) * get_viewport().get_visible_rect().size.aspect()
	h_offset = -ui_shift * half
