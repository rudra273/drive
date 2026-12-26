class_name BikeVisual
extends Node3D
## The motorcycle and its rider. Same public interface as CarVisual, so main.gd, the cameras and the effects can use either.
## Parent it to a Bike with an identity transform and call update_from() once per rendered frame, or leave it alone (showroom).
##
## The Bike's body already leans, so nothing here leans the bike again. Only the rider moves against it: weight to the inside of
## the bend, down behind the screen at speed, up under braking, a foot on the ground at a stop.
## Models come from bike/src/make_bike.py. The rider is one skinned mesh; its bones have no parents and are placed directly in
## bike space each frame (two-bone arms to the turning grips, legs to the pegs), without allocating.

enum Tier { LOW, MEDIUM, HIGH }

const EXHAUSTS: Array[Vector3] = [Vector3(0.183, 0.470, 0.735)]
const Flames := preload("res://game/fx/exhaust_flames.gd")
const DIMS_PATH: String = "res://bike/bike_dims.json"
const MODELS: Array[String] = ["res://bike/bike_low.glb", "res://bike/bike_medium.glb", "res://bike/bike_high.glb"]
const COCKPIT_RADIUS: float = 0.45 ## a camera this close to cockpit_eye switches to the first-person rider
const COCKPIT_LEAVE: float = 0.65

## n name, c paint, f grazing colour, m metalness, r roughness, k clear coat, l flake, a second colour, w light colour, s suit, h helmet,
## x rider's second colour, g fork tubes, i rim pinstripe
const PAINTS: Array[Dictionary] = [
	{n = "Carmine Candy", c = Color("a00410"), f = Color("33000a"), m = 0.62, r = 0.36, k = 1.0, l = 0.8, a = Color("101114"), w = Color("d9dade"), s = Color("1b1c20"), h = Color("16171a"), x = Color("a80a14"), g = Color("b5802a"), i = Color("c01018")},
	{n = "Azure Pearl", c = Color("0a4fae"), f = Color("23106b"), m = 0.62, r = 0.36, k = 1.0, l = 0.8, a = Color("0d0e12"), w = Color("e2e5ea"), s = Color("191b20"), h = Color("d4d8de"), x = Color("0f55c0"), g = Color("b5802a"), i = Color("1f6fe0")},
	{n = "Glacier White", c = Color("b4b8bd"), f = Color("8f9aaa"), m = 0.05, r = 0.45, k = 1.0, l = 0.12, a = Color("b01018"), w = Color("14161a"), s = Color("1c1d21"), h = Color("c8ccd1"), x = Color("b01018"), g = Color("1a1b1e"), i = Color("c01018")},
	{n = "Solar Orange", c = Color("cc4a06"), f = Color("7a2404"), m = 0.40, r = 0.40, k = 1.0, l = 0.7, a = Color("15161a"), w = Color("e0e0de"), s = Color("202125"), h = Color("1a1b1e"), x = Color("d05008"), g = Color("1a1b1e"), i = Color("e0600a")},
	{n = "Racing Green", c = Color("0a4a2c"), f = Color("02180f"), m = 0.55, r = 0.36, k = 1.0, l = 0.8, a = Color("b08a3a"), w = Color("dcd6c4"), s = Color("2a211a"), h = Color("0a4a2c"), x = Color("b08a3a"), g = Color("b5802a"), i = Color("b08a3a")},
	{n = "Matte Graphite", c = Color("3a3f46"), f = Color("2b2f35"), m = 0.55, r = 0.52, k = 0.0, l = 0.0, a = Color("0e0f11"), w = Color("b6e000"), s = Color("17181b"), h = Color("202226"), x = Color("a4cc00"), g = Color("1a1b1e"), i = Color("a4cc00")},
	{n = "Sunburst Yellow", c = Color("d69a08"), f = Color("8f5a00"), m = 0.25, r = 0.40, k = 1.0, l = 0.5, a = Color("111215"), w = Color("f0f0ee"), s = Color("1b1c20"), h = Color("d69a08"), x = Color("d69a08"), g = Color("1a1b1e"), i = Color("e0a810")},
]

# --- hard points of bike/src/make_bike.py
const FRONT := Vector3(0.0, 0.300, -0.71)
const REAR := Vector3(0.0, 0.315, 0.71)
const STEER_POINT := Vector3(0.0, 0.285764, -0.678026)
const STEER_AXIS := Vector3(0.0, 0.913545, 0.406737)
const SWING_PIVOT := Vector3(0.0, 0.405, 0.215)
const GRIP := Vector3(0.283, 0.850, -0.365)
const GRIP_DIR := Vector3(0.943384, -0.130622, 0.304785)

# --- rider poses: pelvis, waist, chest, neck
## The normal riding pose is the one the model was built in (_rest). The others move from it.
const TO_TUCK: Array[Vector3] = [Vector3(0, -0.005, 0.040), Vector3(0, -0.022, 0.020), Vector3(0, -0.055, -0.005), Vector3(0, -0.092, -0.030)]
const TO_SIT: Array[Vector3] = [Vector3(0, 0.000, -0.020), Vector3(0, 0.016, 0.005), Vector3(0, 0.043, 0.055), Vector3(0, 0.080, 0.095)]
const EYES: Array[Vector3] = [Vector3(0, 0.915, 0.400), Vector3(0, 0.985, 0.370), Vector3(0, 1.055, 0.300), Vector3(0, 1.145, 0.170)]
const SWAY: Array[float] = [0.050, 0.065, 0.090, 0.125] ## how far each point moves to the inside of a full lean
const FOOT_DOWN := Vector3(-0.300, 0.107, 0.150) ## left ankle at a stop

@onready var cockpit_eye: Marker3D = $CockpitEye
@onready var hood_eye: Marker3D = $HoodEye

## Switches to the first-person rider by itself when the active camera sits at cockpit_eye.
@export var auto_cockpit: bool = true

var dims: Dictionary = {}
var paint_index: int = 0
var tier: int = -1
var headlights: bool = false
var cockpit_view: bool = false
## 0 clean .. 1 filthy. Set with set_dirt().
var dirt: float = 0.0

var _body: MeshInstance3D
var _glass: MeshInstance3D
var _fork: MeshInstance3D
var _swing: MeshInstance3D
var _wheel_f: MeshInstance3D
var _wheel_r: MeshInstance3D
var _screen: MeshInstance3D
var _rider: MeshInstance3D
var _contact: MeshInstance3D
var _flares: MeshInstance3D
var _skel: Skeleton3D
var _beam: SpotLight3D
var _glow: OmniLight3D ## street and moon light on the bodywork at night
var _flames: Flames = Flames.new()

var _m_body: ShaderMaterial
var _m_fork: ShaderMaterial
var _m_swing: ShaderMaterial
var _m_glass: ShaderMaterial
var _m_rider: ShaderMaterial
var _m_screen: ShaderMaterial
var _m_flare: ShaderMaterial
var _m_contact: ShaderMaterial
var _m_wheel: Array[ShaderMaterial] = []
var _m_solid: Array[ShaderMaterial] = []
var _m_dirty: Array[ShaderMaterial] = []

# --- rider, all smoothed
var _tuck: float = 0.0
var _sit: float = 0.0
var _hang: float = 0.0
var _look: float = 0.0
var _down: float = 1.0
var _twist: float = 0.0
var _pts: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _rest: Array[Vector3] = [] ## joints in the bind pose: 4 spine, 6 right side, 6 left side
var _inv: Array[Basis] = []    ## inverse limb frames in the bind pose
var _arm := Vector2(0.292, 0.262)
var _leg := Vector2(0.46, 0.44)

var _blur: Vector2 = Vector2.ZERO
var _heat: Vector2 = Vector2.ZERO
var _brake_level: float = 0.0
var _brake_shown: float = -1.0
var _slide_shown: float = 9.0
var _display_timer: float = 0.0
var _light_timer: float = 0.0
var _light_again: int = 0
var _light_key: Vector4 = Vector4(-1.0, 0.0, 0.0, 0.0)
var _sun: DirectionalLight3D


func _ready() -> void:
	process_priority = 200      # after the camera rig (100): the cockpit check needs this frame's camera
	var f: FileAccess = FileAccess.open(DIMS_PATH, FileAccess.READ)
	if f != null:
		var d: Variant = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			dims = d
	_make_materials()
	_make_nodes()
	set_paint(paint_index)
	var t: int = tier if tier >= 0 else Tier.HIGH
	tier = -1
	set_quality(t)
	set_headlights(headlights)
	pose_showroom(0.0, 0.6)


# --------------------------------------------------------------- public interface

func paint_names() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for p: Dictionary in PAINTS:
		out.append(p.n)
	return out


func paint_color(i: int) -> Color:
	return PAINTS[posmod(i, PAINTS.size())].c


func set_paint(i: int) -> void:
	paint_index = posmod(i, PAINTS.size())
	if _m_body == null:
		return
	var p: Dictionary = PAINTS[paint_index]
	for m: ShaderMaterial in _m_solid:
		m.set_shader_parameter(&"base_color", p.c)
		m.set_shader_parameter(&"flop_color", p.f)
		m.set_shader_parameter(&"metal", p.m)
		m.set_shader_parameter(&"rough", p.r)
		m.set_shader_parameter(&"coat", p.k)
		m.set_shader_parameter(&"flake", p.l)
		m.set_shader_parameter(&"accent_color", p.a)
		m.set_shader_parameter(&"light_color", p.w)
	_m_rider.set_shader_parameter(&"suit_color", p.s)
	_m_rider.set_shader_parameter(&"accent_color", p.x)
	_m_rider.set_shader_parameter(&"shell_color", p.h)
	for m: ShaderMaterial in _m_wheel:
		m.set_shader_parameter(&"stripe_color", p.i)
	_apply_palette(p.g)


## 0 clean .. 1 filthy. Cheap to call every frame: small changes are held back until they show.
func set_dirt(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	if absf(amount - dirt) < 0.004 and (amount > 0.0 or dirt == 0.0):
		return
	dirt = amount
	for m: ShaderMaterial in _m_dirty:
		m.set_shader_parameter(&"dirt", dirt)


## Colour of the local ground, as seen on the bike.
func set_dirt_color(c: Color) -> void:
	for m: ShaderMaterial in _m_dirty:
		m.set_shader_parameter(&"dirt_col", c)


func set_quality(t: int) -> void:
	t = clampi(t, 0, 2)
	_flames.set_quality(t)
	if _body == null or t == tier:
		tier = t
		return
	tier = t
	var solid: Shader = load("res://bike/shaders/bike_solid_low.gdshader" if t == Tier.LOW else "res://bike/shaders/bike_solid.gdshader")
	for m: ShaderMaterial in _m_solid:
		m.shader = solid
	var root: Node = (load(MODELS[t]) as PackedScene).instantiate()
	_dress(_body, root, "Body", _m_body)
	_dress(_glass, root, "Glass", _m_glass)
	_dress(_swing, root, "Swing", _m_swing)
	_dress(_wheel_f, root, "WheelF", _m_wheel[0])
	_dress(_wheel_r, root, "WheelR", _m_wheel[1])
	_dress(_screen, root, "Screen", _m_screen)
	root.free()
	_dress_near()


func set_night(on: bool) -> void:
	if _glow != null:
		_glow.visible = on


func set_headlights(on: bool) -> void:
	headlights = on
	if _m_body == null:
		return
	_m_body.set_shader_parameter(&"head", 1.0 if on else 0.0)
	_m_body.set_shader_parameter(&"tail", 1.0 if on else 0.0)
	_m_screen.set_shader_parameter(&"power", 0.45 if on else 1.0)      # the dash dims itself at night
	_flares.visible = on
	_brake_shown = -1.0
	_set_brake_lamp(_brake_level)
	_beam.visible = on


## First person: no helmet, arms coming from below the eye, live dash, and the near parts in full detail at every level.
func set_cockpit_view(on: bool) -> void:
	if on == cockpit_view or _body == null:
		return
	cockpit_view = on
	_screen.visible = on
	_dress_near()
	_pose_rider(_fork.transform)


## Poses the bike and its rider from the physics state. Call once per rendered frame.
func update_from(v: Bike, delta: float) -> void:
	if _body == null or v == null or v.wheels.size() < 2:
		return
	var front: WheelState = v.wheels[0]
	var rear: WheelState = v.wheels[1]
	_pose_front(front.steer, front.hub_local.y, front.spin)
	_pose_rear(rear.hub_local.y, rear.spin)
	var ease_b: float = 1.0 - exp(-delta * 10.0)
	_blur.x = lerpf(_blur.x, smoothstep(26.0, 85.0, absf(front.omega)), ease_b)
	_blur.y = lerpf(_blur.y, smoothstep(26.0, 85.0, absf(rear.omega)), ease_b)
	var hard: float = v.brake * clampf(v.speed / 45.0, 0.0, 1.0)
	var cool: float = 0.12 + v.speed * 0.004
	_heat.x = clampf(_heat.x + (hard * 0.55 - _heat.x * cool) * delta, 0.0, 1.0)
	_heat.y = clampf(_heat.y + (hard * 0.20 - _heat.y * cool) * delta, 0.0, 1.0)
	_m_wheel[0].set_shader_parameter(&"blur", _blur.x)
	_m_wheel[1].set_shader_parameter(&"blur", _blur.y)
	_m_wheel[0].set_shader_parameter(&"disc_heat", smoothstep(0.45, 1.0, _heat.x) * 1.2)
	_m_wheel[1].set_shader_parameter(&"disc_heat", smoothstep(0.45, 1.0, _heat.y) * 1.2)
	_brake_level = move_toward(_brake_level, 1.0 if v.brake > 0.03 or v.handbrake > 0.1 else 0.0, delta * 14.0)
	_set_brake_lamp(_brake_level)
	_pose_contact(front, rear, v.lean)
	_flames.burn(v.nitro_active, delta)

	var push: float = maxf(v.throttle, 1.0 if v.nitro_active else 0.0)
	var stopping: float = v.brake * smoothstep(4.0, 14.0, v.speed)
	var stopped: bool = v.speed < 0.9 and not v.fallen and rear.grounded
	_down = move_toward(_down, 1.0 if stopped else 0.0, delta * (2.2 if stopped else 4.0))
	_tuck = lerpf(_tuck, smoothstep(26.0, 58.0, v.speed) * (0.35 + 0.65 * smoothstep(0.1, 0.6, push)) * (1.0 - stopping) * (1.0 - smoothstep(0.35, 0.75, absf(v.lean)) * 0.6), 1.0 - exp(-delta * 3.0))
	_sit = lerpf(_sit, maxf(stopping, 0.55 * (1.0 - smoothstep(1.0, 9.0, v.speed))) * (1.0 - absf(_hang) * 0.6), 1.0 - exp(-delta * 5.5))
	_hang = lerpf(_hang, clampf(v.lean / 0.75, -1.0, 1.0) * smoothstep(5.0, 14.0, v.speed) * (0.0 if v.fallen else 1.0), 1.0 - exp(-delta * 5.0))
	_look = lerpf(_look, clampf(v.steer * 0.35 + v.lean * 0.25, -0.45, 0.45), 1.0 - exp(-delta * 6.0))
	_twist = lerpf(_twist, push, 1.0 - exp(-delta * 14.0))
	_pose_rider(_fork.transform)
	if cockpit_view:
		_display_timer -= delta
		_m_screen.set_shader_parameter(&"rev", clampf(v.rpm / maxf(v.redline * 1.06, 1.0), 0.0, 1.0))
		if _display_timer <= 0.0:
			_display_timer = 0.1
			_m_screen.set_shader_parameter(&"speed", v.speed * 3.6)
			_m_screen.set_shader_parameter(&"gear", v.gear)


## Shows the nitro flames for a moment behind the loading screen, so their shader compiles there.
func prewarm_flames(on: bool) -> void:
	_flames.prewarm(on)


## Showroom: steers (+ = right) and rolls the wheels without a Bike. The rider is in the riding position, feet on the pegs.
func pose_showroom(steer: float, spin: float, brake: float = 0.0) -> void:
	_flames.put_out()
	_pose_front(steer, FRONT.y, spin)
	_pose_rear(REAR.y, spin)
	_set_brake_lamp(brake)
	_contact.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.012, 0.0))
	_contact.visible = true
	pose_rider(0.25, 0.0, 0.0, clampf(steer * 0.8, -0.4, 0.4), 0.0)


## For menus and tests. tuck, sit, foot 0..1; hang -1..1, + = weight to the right; look rad, + = right.
func pose_rider(tuck: float, sit: float, hang: float, look: float, foot: float) -> void:
	_tuck = tuck
	_sit = sit
	_hang = hang
	_look = look
	_down = foot
	_twist = 0.0
	_pose_rider(_fork.transform)


## For the showroom and tests: 0 = sharp spokes, 1 = fully blurred.
func set_wheel_blur(b: float) -> void:
	for m: ShaderMaterial in _m_wheel:
		m.set_shader_parameter(&"blur", b)


## Turn signals, for menus or later use: -1 left, 1 right, 0 off.
func set_indicator(side: int) -> void:
	_m_body.set_shader_parameter(&"turn_l", 1.0 if side < 0 else 0.0)
	_m_body.set_shader_parameter(&"turn_r", 1.0 if side > 0 else 0.0)


## Call after switching time of day to skip the half-second poll.
func refresh_ground_light() -> void:
	_light_timer = 0.0
	_light_again = 3


## light = what a white, upward-facing surface next to the bike would look like (linear).
func set_ground_light(light: Color) -> void:
	var g: Vector3 = Vector3(light.r, light.g, light.b) * 0.17
	for m: ShaderMaterial in _m_dirty:
		m.set_shader_parameter(&"ground_light", g)


# --------------------------------------------------------------- bike

func _process(delta: float) -> void:
	_light_timer -= delta
	if _light_timer <= 0.0:
		_light_timer = 0.5
		_measure_ground_light()
	if not auto_cockpit:
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		# Both as drawn this frame. The raw physics position is up to a tick away, which at speed is more than the radius.
		# From the body, like the camera itself: a point of its own would be a tick late after a jump to another place.
		var body: Node3D = get_parent() as Node3D
		var eye: Vector3 = cockpit_eye.global_position
		if body != null:
			eye = body.get_global_transform_interpolated() * body.to_local(eye)
		var seen: Vector3 = cam.get_global_transform_interpolated().origin if cam.is_physics_interpolated() else cam.global_position
		set_cockpit_view(eye.distance_to(seen) < (COCKPIT_LEAVE if cockpit_view else COCKPIT_RADIUS))


## hub: height of the axle in bike space. The wheel moves along the fork, so that it stands on the ground at that height.
func _pose_front(steer: float, hub: float, spin: float) -> void:
	var b: Basis = Basis(STEER_AXIS, -steer)
	var axle: Vector3 = STEER_POINT + b * (FRONT - STEER_POINT)
	var travel: float = (hub - axle.y) / STEER_AXIS.y
	_fork.transform = Transform3D(b, STEER_POINT)
	_wheel_f.transform = Transform3D(b * Basis(Vector3.RIGHT, -spin), axle + STEER_AXIS * travel)
	if absf(travel - _slide_shown) > 0.0002:
		_slide_shown = travel
		_m_fork.set_shader_parameter(&"slide", STEER_AXIS * travel)


func _pose_rear(hub: float, spin: float) -> void:
	var arm: Vector3 = REAR - SWING_PIVOT
	var turn: float = atan2(arm.y, arm.z) - asin(clampf((hub - SWING_PIVOT.y) / arm.length(), -0.9, 0.9))
	var b: Basis = Basis(Vector3.RIGHT, turn)
	_swing.transform = Transform3D(b, SWING_PIVOT)
	_wheel_r.transform = Transform3D(Basis(Vector3.RIGHT, -spin), SWING_PIVOT + b * arm)


func _set_brake_lamp(brake: float) -> void:
	if brake != _brake_shown:
		_brake_shown = brake
		_m_body.set_shader_parameter(&"brake", brake)
		_m_flare.set_shader_parameter(&"tail", 0.3 + 0.7 * brake)


## Lies on the ground under the tyres whatever the lean, reaches out under the leaned bike, and goes when both wheels are up.
func _pose_contact(front: WheelState, rear: WheelState, lean: float) -> void:
	if not front.grounded and not rear.grounded:
		_contact.visible = false
		return
	_contact.visible = true
	var up: Vector3 = Vector3.ZERO
	var at: Vector3 = Vector3.ZERO
	var count: float = 0.0
	if front.grounded:
		up += front.normal
		at += front.contact
		count += 1.0
	if rear.grounded:
		up += rear.normal
		at += rear.contact
		count += 1.0
	up = up.normalized()
	var g: Transform3D = global_transform
	var right: Vector3 = (-g.basis.z).cross(up).normalized()
	var tilt: float = clampf(sin(lean), -0.9, 0.9)
	var origin: Vector3 = Plane(up, at / count).project(g.origin) + up * 0.012 + right * (tilt * 0.16)
	_contact.global_transform = Transform3D(Basis(right * (1.0 + absf(tilt) * 0.55), up, right.cross(up)), origin)


# --------------------------------------------------------------- rider

## Axes of a limb: y along it, x towards `hint`.
func _limb(from: Vector3, to: Vector3, hint: Vector3) -> Basis:
	var y: Vector3 = (to - from).normalized()
	var z: Vector3 = hint.cross(y).normalized()
	return Basis(y.cross(z), y, z)


## Middle joint of a two-bone limb bent towards `pole`.
func _joint(a: Vector3, c: Vector3, l: Vector2, pole: Vector3) -> Vector3:
	var d: Vector3 = c - a
	var n: float = clampf(d.length(), 0.05, l.x + l.y - 0.004)
	var dir: Vector3 = d.normalized()
	var k: float = (l.x * l.x - l.y * l.y + n * n) / (2.0 * n)
	return a + dir * k + (pole - dir * pole.dot(dir)).normalized() * sqrt(maxf(l.x * l.x - k * k, 0.0))


func _put(bone: int, from: Vector3, to: Vector3, hint: Vector3) -> void:
	_skel.set_bone_pose(bone, Transform3D(_limb(from, to, hint) * _inv[bone], from))


func _pose_rider(fork: Transform3D) -> void:
	if _skel == null:
		return
	var tuck: float = _tuck
	var sit: float = _sit
	var hang: float = _hang
	if cockpit_view:      # the eye does not move with the body here, so the body hardly moves either
		tuck *= 0.15
		sit *= 0.10
		hang *= 0.35
	var roll: float = hang * 0.16
	for i: int in 4:
		var p: Vector3 = EYES[i] if cockpit_view else _rest[i]
		p += TO_TUCK[i] * tuck + TO_SIT[i] * sit
		p.x += SWAY[i] * hang - 0.022 * _down * (1.0 - i * 0.2)
		p.y -= 0.018 * absf(hang) * i / 3.0
		_pts[i] = p
	var across: Vector3 = Vector3(cos(roll), -sin(roll), -0.10 * hang)      # shoulders dip and turn into the bend
	for i: int in 3:
		_put(i, _pts[i], _pts[i + 1], across)
	if cockpit_view:
		_skel.set_bone_pose(3, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), _pts[2]))
	else:
		# eyes stay near level and on the road: the head undoes part of the lean and turns to the exit
		var head: Basis = Basis(Vector3.UP, -_look) * Basis(Vector3.BACK, 0.30 * hang) * Basis(Vector3.RIGHT, 0.10 * tuck - 0.05 * sit)
		_skel.set_bone_pose(3, Transform3D(head, _pts[3]))
	var chest: Transform3D = Transform3D(_limb(_pts[2], _pts[3], across) * _inv[2], _pts[2])
	var pelvis: Transform3D = Transform3D(_limb(_pts[0], _pts[1], across) * _inv[0], _pts[0])
	for side: int in 2:
		var o: int = 4 + side * 6
		var s: float = 1.0 if side == 0 else -1.0
		# --- arm: the hand is fixed to the grip and turns with the bars; the right one also turns the throttle
		var hand: Basis = fork.basis
		var grip: Vector3 = Vector3(GRIP.x * s, GRIP.y, GRIP.z)
		if side == 0:
			hand = hand * Basis(GRIP_DIR, 0.30 * _twist)
		var wrist: Vector3 = fork * (grip - STEER_POINT) + hand * (_rest[o + 2] - grip)
		var shoulder: Vector3 = chest * (_rest[o] - _rest[2])
		var pole: Vector3 = Vector3(s * (0.80 - 0.25 * tuck), -0.52 - 0.35 * tuck, 0.28)
		if cockpit_view:
			pole = Vector3(s * 0.55, -0.80, 0.20)
		var elbow: Vector3 = _joint(shoulder, wrist, _arm, pole)
		var out: Vector3 = elbow - (shoulder + wrist) * 0.5
		_put(o, shoulder, elbow, out)
		_put(o + 1, elbow, wrist, out)
		_skel.set_bone_pose(o + 2, Transform3D(hand, wrist))
		# --- leg: foot on the peg, or the left one on the ground
		var hip: Vector3 = pelvis * (_rest[o + 3] - _rest[0])
		var ankle: Vector3 = _rest[o + 5]
		var foot: Basis = Basis.IDENTITY
		var open: float = maxf(hang * s, 0.0)
		var knee_to: Vector3 = Vector3(s * (0.42 + 1.1 * open), -0.10, -0.95)
		if side == 1 and _down > 0.0:
			var k: float = smoothstep(0.0, 1.0, _down)
			ankle = ankle.lerp(FOOT_DOWN, k) + Vector3(-0.10, 0.02, 0.0) * (4.0 * k * (1.0 - k))
			foot = Basis(Vector3.UP, 0.22 * k)
			knee_to = knee_to.lerp(Vector3(-0.35, 0.0, -1.0), k)
		foot = foot * Basis(Vector3.BACK, -0.10 * open * s)
		var knee: Vector3 = _joint(hip, ankle, _leg, knee_to)
		var front: Vector3 = knee - (hip + ankle) * 0.5
		_put(o + 3, hip, knee, front)
		_put(o + 4, knee, ankle, front)
		_skel.set_bone_pose(o + 5, Transform3D(foot, ankle))


func _make_rider() -> void:
	var joints: Dictionary = dims.get("joints", {})
	_skel = Skeleton3D.new()
	_skel.name = "Rig"
	_skel.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_skel)
	var skin: Skin = Skin.new()
	for n: String in ["Pelvis", "Spine", "Chest", "Head", "UarmR", "FarmR", "HandR", "ThighR", "ShinR", "FootR", "UarmL", "FarmL", "HandL", "ThighL", "ShinL", "FootL"]:
		var a: Array = joints[n]
		var p: Vector3 = Vector3(a[0], a[1], a[2])
		var b: int = _skel.add_bone(n)
		_skel.set_bone_rest(b, Transform3D(Basis.IDENTITY, p))
		skin.add_bind(b, Transform3D(Basis.IDENTITY, -p))
		_rest.append(p)
		_inv.append(Basis.IDENTITY)
	for i: int in 3:
		_inv[i] = _limb(_rest[i], _rest[i + 1], Vector3.RIGHT).inverse()
	for o: int in [4, 10]:
		for k: int in [0, 3]:
			var hint: Vector3 = _rest[o + k + 1] - (_rest[o + k] + _rest[o + k + 2]) * 0.5
			_inv[o + k] = _limb(_rest[o + k], _rest[o + k + 1], hint).inverse()
			_inv[o + k + 1] = _limb(_rest[o + k + 1], _rest[o + k + 2], hint).inverse()
	_arm = Vector2(_rest[4].distance_to(_rest[5]), _rest[5].distance_to(_rest[6]))
	_leg = Vector2(_rest[7].distance_to(_rest[8]), _rest[8].distance_to(_rest[9]))
	_rider = MeshInstance3D.new()
	_rider.name = "Rider"
	_rider.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rider.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_rider.skin = skin
	_rider.custom_aabb = AABB(Vector3(-0.8, 0.0, -0.9), Vector3(1.6, 1.8, 1.8))
	_skel.add_child(_rider)
	_rider.skeleton = NodePath("..")


# --------------------------------------------------------------- set-up

func _mat(path: String) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(path)
	return m


func _make_materials() -> void:
	const OWN: String = "res://bike/shaders/"
	_m_body = _mat(OWN + "bike_solid.gdshader")
	_m_fork = _mat(OWN + "bike_solid.gdshader")
	_m_swing = _mat(OWN + "bike_solid.gdshader")
	_m_solid = [_m_body, _m_fork, _m_swing]
	_m_body.set_shader_parameter(&"livery", load("res://bike/tex_livery.png"))
	_m_fork.set_shader_parameter(&"livery_on", 0.0)
	_m_fork.set_shader_parameter(&"origin", STEER_POINT)
	_m_swing.set_shader_parameter(&"livery_on", 0.0)
	_m_swing.set_shader_parameter(&"origin", SWING_PIVOT)
	_m_glass = _mat(OWN + "bike_glass.gdshader")
	_m_rider = _mat(OWN + "bike_rider.gdshader")
	_m_rider.set_shader_parameter(&"map", load("res://bike/tex_rider.png"))
	_m_rider.set_shader_parameter(&"bumps", load("res://bike/tex_rider_n.png"))
	_m_screen = _mat(OWN + "bike_display.gdshader")
	for i: int in 2:
		var m: ShaderMaterial = _mat(OWN + "bike_wheel.gdshader")
		m.set_shader_parameter(&"tube", 0.060 if i == 0 else 0.090)
		m.set_shader_parameter(&"ring", 0.240 if i == 0 else 0.225)
		_m_wheel.append(m)
	_m_flare = _mat("res://car/shaders/flare.gdshader")
	_m_flare.set_shader_parameter(&"head", 0.7)
	_m_contact = _mat("res://car/shaders/contact.gdshader")
	_m_contact.set_shader_parameter(&"tex", load("res://bike/tex_contact.png"))
	_m_contact.render_priority = -1
	_m_dirty = [_m_body, _m_fork, _m_swing, _m_glass, _m_rider, _m_wheel[0], _m_wheel[1]]
	var mask: Texture2D = load("res://car/tex_dirt.res")
	for m: ShaderMaterial in _m_dirty:
		m.set_shader_parameter(&"dirt_tex", mask)
		m.set_shader_parameter(&"dirt_axles", Vector2(FRONT.z, REAR.z))
		m.set_shader_parameter(&"dirt_zone", Vector4(0.22, 0.85, 0.35, 0.95))


func _apply_palette(fork: Color) -> void:
	# rgb is linear here, w = roughness. Order matches P in bike/src/make_bike.py
	var g: Color = fork.srgb_to_linear()
	var pal: Array[Vector4] = [
		Vector4(0.1, 0.1, 0.1, 0.3), Vector4(0.1, 0.1, 0.1, 0.3), Vector4(0.008, 0.008, 0.009, 0.14), Vector4(0.022, 0.022, 0.024, 0.58),
		Vector4(0.34, 0.345, 0.36, 0.36), Vector4(0.050, 0.051, 0.054, 0.50), Vector4(0.11, 0.10, 0.088, 0.38), Vector4(0.55, 0.56, 0.58, 0.12),
		Vector4(g.r, g.g, g.b, 0.26), Vector4(0.014, 0.014, 0.015, 0.75), Vector4(0.020, 0.020, 0.021, 0.62), Vector4(0.33, 0.30, 0.27, 0.32),
		Vector4(0.30, 0.012, 0.012, 0.30), Vector4(0.40, 0.40, 0.41, 0.34), Vector4(0.003, 0.003, 0.003, 0.9), Vector4(0.02, 0.02, 0.02, 0.05),
		Vector4(0.10, 0.10, 0.11, 0.10), Vector4(0.12, 0.004, 0.005, 0.10), Vector4(0.45, 0.13, 0.01, 0.15), Vector4(0.62, 0.63, 0.62, 0.5),
		Vector4(0.80, 0.82, 0.84, 0.03), Vector4(0.20, 0.17, 0.11, 0.40), Vector4(0.075, 0.075, 0.08, 0.55), Vector4(0.026, 0.027, 0.029, 0.26)]
	var metal: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0, 0.9, 0.55, 0.75, 1.0, 0.75, 0.0, 0.0, 0.9, 0.1, 0.9, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.8, 0.5, 0.2]
	for m: ShaderMaterial in _m_solid:
		m.set_shader_parameter(&"pal", pal)
		m.set_shader_parameter(&"pal_m", metal)


func _mesh_node(n: String) -> MeshInstance3D:
	var m: MeshInstance3D = MeshInstance3D.new()
	m.name = n
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# posed every rendered frame, so the engine must not interpolate it again
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(m)
	return m


func _make_nodes() -> void:
	_body = _mesh_node("Body")
	_fork = _mesh_node("Fork")
	_swing = _mesh_node("Swing")
	_wheel_f = _mesh_node("WheelF")
	_wheel_r = _mesh_node("WheelR")
	_screen = _mesh_node("Screen")
	_screen.visible = false
	_make_rider()
	_glass = _mesh_node("Glass")
	# one simplified caster for bike and rider: a single draw per shadow split
	var caster: MeshInstance3D = _mesh_node("ShadowProxy")
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var sr: Node = (load("res://bike/bike_shadow.glb") as PackedScene).instantiate()
	caster.mesh = (sr.find_child("ShadowProxy") as MeshInstance3D).mesh
	sr.free()
	_contact = _mesh_node("ContactShadow")
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(1.8, 3.2)
	pm.material = _m_contact
	_contact.mesh = pm
	_contact.position.y = 0.012
	_flares = _mesh_node("Flares")
	_flares.mesh = _flare_mesh()
	_flares.material_override = _m_flare
	_flares.custom_aabb = AABB(Vector3(-1.0, 0.0, -1.8), Vector3(2.0, 2.0, 3.6))
	add_child(_flames)
	_flames.setup(EXHAUSTS)
	_glow = OmniLight3D.new()
	_glow.name = "NightGlow"
	_glow.position = Vector3(0.6, 2.8, 3.4)
	_glow.omni_range = 6.0
	_glow.light_color = Color(1.0, 0.90, 0.78)
	_glow.light_energy = 3.0
	_glow.light_specular = 0.6
	_glow.visible = false
	add_child(_glow)
	_beam = SpotLight3D.new()
	_beam.name = "Beam"
	_beam.position = Vector3(0.0, 1.25, -1.05)
	_beam.rotation.x = deg_to_rad(-7.0)
	_beam.light_color = Color(0.92, 0.96, 1.0)
	_beam.light_energy = 40.0
	_beam.spot_range = 85.0
	_beam.spot_angle = 34.0
	_beam.spot_angle_attenuation = 0.7
	_beam.spot_attenuation = 0.8
	_beam.shadow_enabled = false
	_beam.visible = false
	add_child(_beam)


func _dress(target: MeshInstance3D, root: Node, n: String, m: Material) -> void:
	target.mesh = (root.find_child(n) as MeshInstance3D).mesh
	target.set_surface_override_material(0, m)


## Rider and handlebars: the ones of this level, or the best ones in first person.
func _dress_near() -> void:
	var best: bool = cockpit_view or tier == Tier.HIGH
	_m_rider.shader = load("res://bike/shaders/bike_rider_low.gdshader" if tier == Tier.LOW and not cockpit_view else "res://bike/shaders/bike_rider.gdshader")
	var root: Node = (load(MODELS[Tier.HIGH if best else tier]) as PackedScene).instantiate()
	_dress(_rider, root, "Rider", _m_rider)
	_dress(_fork, root, "Fork", _m_fork)
	root.free()


func _flare_mesh() -> ArrayMesh:
	var pts: Array[Vector3] = [Vector3(-0.080, 0.845, -0.76), Vector3(0.080, 0.845, -0.76), Vector3(0.0, 0.945, 0.83)]
	var corner: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var c: PackedColorArray = PackedColorArray()
	var u: PackedVector2Array = PackedVector2Array()
	for i: int in pts.size():
		for k: Vector2 in corner:
			v.append(pts[i])
			n.append(Vector3(0, 0, -1.0 if i < 2 else 1.0))
			c.append(Color(0.8, 0.9, 1.0) if i < 2 else Color(0.8, 0.03, 0.015))
			u.append(k)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = u
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## The bike reflects and is lit by the road under it. Estimates that light from the scene's sun and sky, only when they change.
func _measure_ground_light() -> void:
	if not is_instance_valid(_sun) or not _sun.is_inside_tree() or _sun.get_world_3d() != get_world_3d(): # the next world may be loaded, with a sun of its own
		_sun = null
		var found: Array[Node] = get_tree().root.find_children("*", "DirectionalLight3D", true, false)
		for n in found:
			if (n as DirectionalLight3D).get_world_3d() == get_world_3d():
				_sun = n
				break
	var cam: Camera3D = get_viewport().get_camera_3d()
	var e: Environment = cam.environment if cam != null and cam.environment != null else get_world_3d().environment
	var up: float = 0.0
	var power: float = 0.0
	if _sun != null and _sun.is_visible_in_tree():
		up = maxf(_sun.global_basis.z.y, 0.0)
		power = _sun.light_energy
	var key: Vector4 = Vector4(up, power, e.background_energy_multiplier * e.tonemap_exposure if e != null else 0.0, float(e.sky.get_instance_id() % 9973) if e != null and e.sky != null else 0.0)
	if not key.is_equal_approx(_light_key):
		_light_key = key
		_light_again = 3
	if _light_again <= 0:
		return
	# The engine rebuilds the sky's light map a frame after the sky changes; until then the bake returns the previous sky.
	_light_again -= 1
	_light_timer = 0.1
	var light: Color = Color(0.0, 0.0, 0.0)
	if _sun != null:
		light = _sun.light_color.srgb_to_linear() * (up * power)
	if e != null and e.sky != null:
		var img: Image = RenderingServer.environment_bake_panorama(e.get_rid(), true, Vector2i(16, 8))
		if img != null and not img.is_empty():
			light += img.get_pixel(8, 0)      # irradiance straight up
	elif e != null:
		light += e.ambient_light_color.srgb_to_linear() * e.ambient_light_energy
	set_ground_light(light)
