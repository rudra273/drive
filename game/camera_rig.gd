extends Camera3D
## Player and showroom cameras. Runs per rendered frame on the interpolated car transform.
## Distances, heights and lean come from the vehicle's "camera" entry in vehicle/registry.gd.

enum View { CHASE, FAR, HOOD, COCKPIT, HIGH, SIDE }
const ORDER: Array[int] = [View.CHASE, View.FAR, View.HIGH, View.SIDE, View.HOOD, View.COCKPIT] ## of the camera button
const SIDE_TURN := -0.55 ## rad round to the left, over the middle of the road
## Looking around by finger: radians per canvas unit, how long the view stays after the finger lifts, and how far it goes.
const LOOK_RATE := 0.0062
const LOOK_STAY := 1.6
const LOOK_UP := Vector2(-0.10, 1.10) ## outside: lowest and highest camera
const LOOK_IN := Vector2(1.9, 0.55) ## on board: sideways, and up or down

var car: RigidBody3D
var visual: Node3D
var view := View.CHASE
var showroom := false
## The showroom camera comes to rest.
var still := false
var _pace := 1.0
var look_back := false
## Horizontal share of the frame covered by menus on the left, so the car stays in the open part.
var ui_shift := 0.0
## Off holds the camera still for players who get motion sick: no shake, no sway, less widening at speed.
var shake_on := true
## Nitro is burning: a little wider and rougher, unless shake is off.
var boost := false
## The rider is down: on-board views change to the chase view until they are up again.
var fallen := false
var names: Array = ["Chase", "Far chase", "Hood", "Cockpit"]

## A finger is turning the view.
var look_held := false
var _look := Vector2.ZERO ## turned to the left, camera raised (outside) or view lowered (on board)
var _look_t := 0.0

var _want_dist := Vector2(5.3, 7.6) ## chase, far chase
var _want_height := Vector2(1.62, 2.35)
var _aim := Vector2(0.12, -0.1)
var _anchor := 1.05
var _lean := 1.0
var _chase_lean := 0.0
var _show := 1.0
var _show_up := 0.0
var _yaw := 0.0
var _dist := 5.4
var _lift := 0.0
var _side := 0.0
var _pull := 1.0
var _shake := 0.0
var _rough := 0.0
var _push := 0.0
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

## Called again for every vehicle that is chosen.
func setup(c: RigidBody3D, v: Node3D, cfg: Dictionary) -> void:
	car = c
	visual = v
	names = cfg.names + ["From above", "From the side"]
	_want_dist = Vector2(cfg.dist[0], cfg.dist[1])
	_want_height = Vector2(cfg.height[0], cfg.height[1])
	_aim = Vector2(cfg.aim[0], cfg.aim[1])
	_anchor = cfg.anchor
	_lean = cfg.lean
	_chase_lean = cfg.chase_lean
	_show = cfg.show
	_show_up = cfg.show_height
	fallen = false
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
	_dist = _arm().x
	_pull = 1.0
	_side = 0.0
	_look = Vector2.ZERO
	_head = Vector3.ZERO
	_head_v = Vector3.ZERO

## The car has been carried to another place without stopping: everything the camera remembers in world space turns with it.
func carry(change: Transform3D) -> void:
	global_transform = change * global_transform
	var f := change.basis * Vector3.FORWARD
	_yaw = wrapf(_yaw + atan2(-f.x, -f.z), -PI, PI)

static func after(v: int) -> int:
	return ORDER[(ORDER.find(v) + 1) % ORDER.size()]

func outside() -> bool:
	return fallen or not (view == View.HOOD or view == View.COCKPIT)

## Distance behind and height of the outside views.
func _arm() -> Vector2:
	match view:
		View.FAR: return Vector2(_want_dist.y, _want_height.y)
		View.HIGH: return Vector2(_want_dist.y * 0.95, _anchor + _want_dist.y * 0.62)
		View.SIDE: return Vector2(_want_dist.x * 1.08, lerpf(_anchor, _want_height.x, 0.55))
	return Vector2(_want_dist.x, _want_height.x)

## The view follows the finger: right looks right, down looks down from higher up.
func look_by(units: Vector2) -> void:
	var inside := not outside()
	var by := units * LOOK_RATE * (0.6 if inside else 1.0)
	_look += Vector2(-by.x, by.y)
	if inside:
		_look = _look.clamp(-LOOK_IN, LOOK_IN)
	else:
		_look = Vector2(wrapf(_look.x, -PI, PI), clampf(_look.y, LOOK_UP.x, LOOK_UP.y))

## Goes back behind the vehicle a little after the finger lifts, but only once it is moving: parked, the view stays put.
func _settle_look(speed: float, dt: float) -> void:
	if look_held:
		_look_t = LOOK_STAY
	elif _look != Vector2.ZERO and speed > 2.0:
		_look_t -= dt
		if _look_t <= 0.0:
			_look *= exp(-dt * 3.5)
			if _look.length_squared() < 0.00001:
				_look = Vector2.ZERO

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
	_push = lerpf(_push, 1.0 if boost and shake_on else 0.0, 1.0 - exp(-dt * (6.0 if boost else 2.5)))
	var speed: float = absf(car.speed)
	_settle_look(speed, dt)
	if outside():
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
	if fallen: # a tumbling bike points anywhere
		heading = _yaw
	_yaw = lerp_angle(_yaw, heading, 1.0 - exp(-dt * lerpf(4.5, 8.5, smoothstep(0.0, 40.0, speed))))
	var far_view := view == View.FAR
	var place := _arm()
	var want := place.x + speed * 0.010 + clampf(-car.accel_g.z, -1.2, 1.2) * 0.28
	_dist = lerpf(_dist, want, 1.0 - exp(-dt * 4.0))
	var height := place.y
	var yaw := _yaw + _look.x + (PI if look_back else SIDE_TURN if view == View.SIDE else 0.0)
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(back.z, 0.0, -back.x)
	_side = lerpf(_side, clampf(car.steer_angle * 2.2, -1.0, 1.0) * smoothstep(3.0, 20.0, speed), 1.0 - exp(-dt * 2.6))
	var anchor := xf.origin + Vector3.UP * _anchor
	var arm := (back * _dist + Vector3.UP * (height - _anchor)).rotated(right, -_look.y)
	var pos := anchor + arm - right * _side * 0.35
	var space := car.get_world_3d().direct_space_state
	_ray.from = anchor
	_ray.to = pos + arm.normalized() * 0.3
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
	var buzz := 0.006 * smoothstep(25.0, 80.0, speed) + 0.022 * _rough * smoothstep(3.0, 20.0, speed) + 0.16 * _shake * _shake + 0.012 * _push
	# Slow sway, like a camera car working to keep up. A few centimetres at most.
	pos += _jitter(buzz, 22.0) + _jitter(0.045 * smoothstep(22.0, 75.0, speed), 1.3)
	# Turned away, the vehicle itself is the subject instead of the road ahead.
	var ahead := lerpf(_want_dist.y * 0.30 if view == View.HIGH else _want_dist.x * 0.22 if view == View.SIDE else 3.0, 0.0, smoothstep(0.1, 0.9, _look.length())) if not look_back else 0.5
	var along := Vector3(sin(_yaw), 0.0, cos(_yaw)) if view == View.SIDE and not look_back else back # the road ahead stays in the picture
	var aim := anchor - along * ahead + Vector3.UP * (_aim.x if not far_view else _aim.y) + right * _side * 1.5
	var roll := _side * 0.018
	if _chase_lean > 0.0 and shake_on and not fallen:
		roll += atan2(-xf.basis.x.y, xf.basis.y.y) * _chase_lean * (-1.0 if look_back else 1.0)
	global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(aim, Vector3.UP.rotated(back, -roll))
	fov = lerpf(fov, lerpf(46.0, 67.0 if shake_on else 60.0, smoothstep(5.0, 75.0, speed)) + 5.0 * _push, 1.0 - exp(-dt * 3.0))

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
	var buzz := 0.0012 * smoothstep(20.0, 80.0, speed) + 0.005 * _rough * smoothstep(3.0, 20.0, speed) + 0.03 * _shake * _shake + 0.0022 * _push
	var out := xf * local
	if _lean < 1.0:
		# Riders keep their eyes near level. The place still follows the machine, the view takes over only part of the lean.
		var ahead := -xf.basis.z
		if absf(ahead.y) < 0.95:
			var level := Basis.looking_at(ahead, Vector3.UP)
			var roll := level.y.signed_angle_to(xf.basis.y, ahead) * (_lean if shake_on else 0.0)
			out.basis = level.rotated(ahead, roll) * local.basis
	out.origin += xf.basis * (_head + _jitter(buzz, 26.0))
	var turn := -_side * (1.0 if cockpit else 0.35) + (PI if look_back else 0.0)
	out.basis = out.basis * Basis(Vector3.UP, turn + _look.x) * Basis(Vector3.RIGHT, -_look.y) * Basis(Vector3.FORWARD, _g.x * (0.012 if cockpit else 0.0)) * Basis(Vector3.RIGHT, -_g.z * 0.006)
	global_transform = out.orthonormalized()
	fov = lerpf(fov, lerpf(52.0, 60.0, smoothstep(5.0, 75.0, speed)) + 3.5 * _push, 1.0 - exp(-dt * 3.0))

## Slow tracking shots around the parked car: start angle, sweep, distance, height, look height, fov.
const SHOTS := [
	[-2.50, 0.34, 6.6, 1.05, 0.36, 34.0], [-0.72, -0.30, 6.4, 1.35, 0.36, 34.0],
	[-2.15, 0.24, 5.6, 0.62, 0.42, 38.0], [2.55, 0.28, 7.4, 2.1, 0.30, 32.0]]
const SHOT_TIME := 13.0

func _showroom(xf: Transform3D, dt: float) -> void:
	near = 0.1
	_pace = move_toward(_pace, 0.0 if still else 1.0, dt * 2.0)
	_shot_t += dt * _pace
	if _shot_t > SHOT_TIME:
		_shot_t = 0.0
		_shot = (_shot + 1) % SHOTS.size()
	var s: Array = SHOTS[_shot]
	var k := _shot_t / SHOT_TIME
	var a: float = s[0] + s[1] * (k - 0.5) + atan2(-xf.basis.z.x, -xf.basis.z.z)
	var at := xf.origin + Vector3.UP * (float(s[4]) + _show_up)
	var pos := xf.origin + Vector3(sin(a), 0, cos(a)) * (float(s[2]) * _show) + Vector3.UP * (float(s[3]) + _show_up + 0.12 * k)
	_ray.from = pos + Vector3.UP * 2.5
	_ray.to = pos - Vector3.UP
	var hit := car.get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit:
		pos.y = maxf(pos.y, hit.position.y + 0.4)
	global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(at)
	fov = s[5]
	var half := tan(deg_to_rad(fov) * 0.5) * float(s[2]) * _show * get_viewport().get_visible_rect().size.aspect()
	h_offset = -ui_shift * half
