class_name BuggyVisual
extends Node3D
## The desert buggy. Same interface as CarVisual, so the game can swap one for the other.
## Parent it to the vehicle with an identity transform: origin on the ground, midway between the axles, front -Z.
## Wheels and suspension arms follow a four-wheel Vehicle; without one pose_showroom() is enough. Rivals use BuggyRival instead.

enum Tier { LOW, MEDIUM, HIGH }

## Tail pipes of buggy/src/make_buggy.py, body space.
const EXHAUSTS: Array[Vector3] = [Vector3(-0.52, 0.660, 2.45), Vector3(-0.37, 0.660, 2.45), Vector3(0.37, 0.660, 2.45), Vector3(0.52, 0.660, 2.45)]
const Flames := preload("res://game/fx/exhaust_flames.gd")
const DIMS_PATH: String = "res://buggy/buggy_dims.json"
const MODELS: Array[String] = ["res://buggy/buggy_low.glb", "res://buggy/buggy_medium.glb", "res://buggy/buggy_high.glb"]
const COCKPIT_MODEL: String = "res://buggy/buggy_cockpit.glb"
const STEER_RATIO: float = 5.0          # hand-wheel angle shown per road-wheel angle
const COCKPIT_RADIUS: float = 0.55      # a camera this close to cockpit_eye switches to the detailed interior
const COCKPIT_LEAVE: float = 0.75       # and back again beyond this, so it cannot flicker at the edge
const CABIN_LEVEL: float = 0.20         # exposed light level the driver's eye adapts towards inside
const ARM_REACH: float = 0.45           # upright of the arm mesh, m from its inner pivot

## n name, c paint, d second colour, p pattern (see paint.gdshaderinc), r primer, i number, w wear, f bleaching, g gloss, x scratches,
## e flag, t tubes, s springs and tow hook, m rims
const PAINTS: Array[Dictionary] = [
	{n = "Dune Teal", c = Color("2c6e6c"), d = Color("cfc4a4"), p = 1, r = Color("8d8376"), i = 27, w = 0.72, f = 0.65, g = 0.40, x = 0.8, e = Color("c40d0a"), t = Color("1b1c1d"), s = Color("c22a12"), m = Color("8f8a80")},
	{n = "Rust Baron", c = Color("9a4a1e"), d = Color("2a2522"), p = 4, r = Color("6b5a4c"), i = 8, w = 1.0, f = 0.55, g = 0.20, x = 0.9, e = Color("c9a227"), t = Color("2b2019"), s = Color("c9a227"), m = Color("4a4038")},
	{n = "Salt Flat", c = Color("c9c0aa"), d = Color("a8321c"), p = 3, r = Color("7c7d78"), i = 64, w = 0.55, f = 0.30, g = 0.50, x = 0.7, e = Color("c40d0a"), t = Color("7a1f14"), s = Color("1f5f8f"), m = Color("2a2a2a")},
	{n = "Sundown Red", c = Color("a11d12"), d = Color("d8c69a"), p = 1, r = Color("8a7a6c"), i = 11, w = 0.45, f = 0.35, g = 0.75, x = 0.5, e = Color("e0dccb"), t = Color("d0cbbd"), s = Color("e0b020"), m = Color("c9c2b2")},
	{n = "Storm Blue", c = Color("23466f"), d = Color("d0702a"), p = 2, r = Color("8b8f93"), i = 42, w = 0.60, f = 0.45, g = 0.55, x = 0.7, e = Color("e06a12"), t = Color("20242a"), s = Color("e06a12"), m = Color("9b9994")},
	{n = "Mustard Mile", c = Color("c48a14"), d = Color("1e1d1b"), p = 3, r = Color("8a8070"), i = 5, w = 0.65, f = 0.45, g = 0.45, x = 0.8, e = Color("151515"), t = Color("1a1a1a"), s = Color("b01c10"), m = Color("3a3835")},
	{n = "Fresh Build", c = Color("1c1f22"), d = Color("c23a12"), p = 1, r = Color("6f7274"), i = 90, w = 0.12, f = 0.05, g = 1.0, x = 0.12, e = Color("c43a12"), t = Color("c23a12"), s = Color("d9d4c8"), m = Color("c23a12")},
]

@onready var cockpit_eye: Marker3D = $CockpitEye
@onready var hood_eye: Marker3D = $HoodEye

## Switches to the detailed interior by itself when the active camera sits at cockpit_eye.
@export var auto_cockpit: bool = true

var dims: Dictionary = {}
var paint_index: int = 0
var tier: int = -1
var headlights: bool = false
var cockpit_view: bool = false
## 0 clean .. 1 filthy. Set with set_dirt().
var dirt: float = 0.0

var _body: MeshInstance3D
var _interior: MeshInstance3D
var _steering: MeshInstance3D
var _cockpit: MeshInstance3D
var _contact: MeshInstance3D
var _flares: MeshInstance3D
var _flag: MeshInstance3D
var _wheels: MultiMeshInstance3D      ## four wheels, one draw
var _arms: MultiMeshInstance3D        ## four corners of suspension, one draw
var _beam: SpotLight3D
var _glow: OmniLight3D ## moon and camp light on the bodywork at night, which is otherwise nearly black
var _flames: Flames = Flames.new()
var _hubs: PackedVector3Array = PackedVector3Array()
var _blur: float = 0.0
var _radius: float = 0.46
var _arm_x: float = 0.36
var _steer_axis: Vector3 = Vector3(0.0, 0.407, 0.914)
var _wind: float = 0.14
var _wind_to: float = 0.14
var _wave: float = 0.0

var _m_paint: ShaderMaterial
var _m_trim: ShaderMaterial
var _m_glass: ShaderMaterial
var _m_lights: ShaderMaterial
var _m_interior: ShaderMaterial
var _m_cockpit: ShaderMaterial
var _m_display: ShaderMaterial
var _m_wheel: ShaderMaterial
var _m_flag: ShaderMaterial
var _m_flare: ShaderMaterial
var _m_contact: ShaderMaterial
var _m_dirty: Array[ShaderMaterial] = []
var _m_grounded: Array[ShaderMaterial] = []

var _brake_shown: float = -1.0
var _reverse_shown: float = -1.0
var _brake_level: float = 0.0
var _display_timer: float = 0.0
var _light_timer: float = 0.0
var _light_again: int = 0
var _light_key: Vector4 = Vector4(-1.0, 0.0, 0.0, 0.0)
var _sun: DirectionalLight3D
var _flip: Basis = Basis(Vector3.UP, PI)


func _ready() -> void:
	process_priority = 200      # after the camera rig (100): the cockpit check needs this frame's camera
	_load_dims()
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
	if _m_paint == null:
		return
	var p: Dictionary = PAINTS[paint_index]
	_m_paint.set_shader_parameter(&"base_color", p.c)
	_m_paint.set_shader_parameter(&"second_color", p.d)
	_m_paint.set_shader_parameter(&"pattern", p.p)
	_m_paint.set_shader_parameter(&"primer", p.r)
	_m_paint.set_shader_parameter(&"number", float(p.i))
	_m_paint.set_shader_parameter(&"fade", p.f)
	_m_paint.set_shader_parameter(&"gloss", p.g)
	_m_paint.set_shader_parameter(&"scratch", p.x)
	for m: ShaderMaterial in [_m_paint, _m_trim, _m_wheel, _m_interior, _m_cockpit]:
		m.set_shader_parameter(&"wear", p.w)
	_m_flag.set_shader_parameter(&"tint", p.e)
	_m_wheel.set_shader_parameter(&"rim_color", p.m)
	_apply_palette(p)


## 0 clean .. 1 filthy. Cheap to call every frame: small changes are held back until they show.
func set_dirt(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	if absf(amount - dirt) < 0.004 and (amount > 0.0 or dirt == 0.0):
		return
	dirt = amount
	for m: ShaderMaterial in _m_dirty:
		m.set_shader_parameter(&"dirt", dirt)


## Colour of the local ground, as seen on the buggy.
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
	var root: Node = (load(MODELS[t]) as PackedScene).instantiate()
	_m_paint.shader = load("res://buggy/shaders/paint_low.gdshader" if t == Tier.LOW else "res://buggy/shaders/paint.gdshader")
	_dress(_body, root, "Body")
	_dress(_interior, root, "Interior")
	if not cockpit_view:
		_dress(_steering, root, "Steering")
	_dress(_flag, root, "Flag")
	_wheels.multimesh.mesh = _mesh_of(root, "Wheel")
	_wheels.material_override = _m_wheel
	_arms.multimesh.mesh = _mesh_of(root, "Arm")
	_arms.material_override = _m_trim
	root.free()


func set_night(on: bool) -> void:
	if _glow != null:
		_glow.visible = on


func set_headlights(on: bool) -> void:
	headlights = on
	if _m_lights == null:
		return
	var k: float = 1.0 if on else 0.0
	_m_lights.set_shader_parameter(&"head", k)
	_m_lights.set_shader_parameter(&"tail", k)
	_m_cockpit.set_shader_parameter(&"dash_lamp", k)
	_flares.visible = on
	_beam.visible = on
	_brake_shown = -1.0
	_set_rear_lamps(_brake_level, maxf(_reverse_shown, 0.0))


## Shows the panel, gauges and switches instead of the cabin meant to be seen from outside.
func set_cockpit_view(on: bool) -> void:
	if on == cockpit_view or _body == null:
		return
	cockpit_view = on
	var root: Node = (load(COCKPIT_MODEL if on else MODELS[tier]) as PackedScene).instantiate()
	if on:
		if _cockpit.mesh == null:
			_dress(_cockpit, root, "Cockpit", true)
		_dress(_steering, root, "SteeringHi", true)
	else:
		_dress(_steering, root, "Steering")
	root.free()
	_cockpit.visible = on
	_interior.visible = not on


## Poses the buggy from the physics state. Call once per rendered frame.
func update_from(v: Vehicle, delta: float) -> void:
	if _body == null or v == null:
		return
	var ws: Array[WheelState] = v.wheels
	if ws.size() < 4:
		return
	var om: float = 0.0
	for i: int in 4:
		var w: WheelState = ws[i]
		_hubs[i] = w.hub_local
		om = maxf(om, absf(w.omega))
		_pose_wheel(i, w.steer, w.spin)
	_blur = lerpf(_blur, smoothstep(14.0, 46.0, om), 1.0 - exp(-delta * 9.0))
	_m_wheel.set_shader_parameter(&"blur", _blur)
	_steering.basis = Basis(_steer_axis, -v.steer_angle * STEER_RATIO)
	_brake_level = move_toward(_brake_level, 1.0 if v.brake > 0.03 else 0.0, delta * 14.0)
	_set_rear_lamps(_brake_level, 1.0 if v.gear < 0 else 0.0)
	_wind_to = clampf(0.14 + absf(v.speed) / 38.0, 0.14, 1.0)
	_pose_contact(ws)
	_flames.burn(v.nitro_active, delta)
	if cockpit_view:
		_display_timer -= delta
		_m_display.set_shader_parameter(&"rev", clampf(v.rpm / maxf(v.redline * 1.06, 1.0), 0.0, 1.0))
		if _display_timer <= 0.0:
			_display_timer = 0.1
			_m_display.set_shader_parameter(&"speed", absf(v.speed) * 3.6)
			_m_display.set_shader_parameter(&"gear", v.gear)


## Shows the nitro flames for a moment behind the loading screen, so their shader compiles there.
func prewarm_flames(on: bool) -> void:
	_flames.prewarm(on)


## Showroom helper: steers (+ = right) and rolls the wheels without a Vehicle.
func pose_showroom(steer: float, spin: float, brake: float = 0.0) -> void:
	_flames.put_out()
	_wind_to = 0.14
	for i: int in 4:
		_pose_wheel(i, steer if i < 2 else 0.0, spin)
	_steering.basis = Basis(_steer_axis, -steer * STEER_RATIO)
	_set_rear_lamps(brake, 0.0)


## For the showroom and tests: 0 = sharp rims and knobs, 1 = fully blurred.
func set_wheel_blur(b: float) -> void:
	_m_wheel.set_shader_parameter(&"blur", b)


## Call after switching time of day to skip the half-second poll.
func refresh_ground_light() -> void:
	_light_timer = 0.0
	_light_again = 3


## light = what a white, upward-facing surface next to the buggy would look like (linear).
func set_ground_light(light: Color) -> void:
	var g: Vector3 = Vector3(light.r, light.g, light.b) * 0.17
	for m: ShaderMaterial in _m_grounded:
		m.set_shader_parameter(&"ground_light", g)


# --------------------------------------------------------------- internals

func _process(delta: float) -> void:
	_wind = lerpf(_wind, _wind_to, 1.0 - exp(-delta * 2.5))
	_wave = fmod(_wave + delta * (2.4 + 20.0 * _wind), TAU * 1000.0)
	_m_flag.set_shader_parameter(&"wind", _wind)
	_m_flag.set_shader_parameter(&"wave", _wave)
	_light_timer -= delta
	if _light_timer <= 0.0:
		_light_timer = 0.5
		_measure_ground_light()
	if not auto_cockpit:
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		# From the body, like the camera itself: a point of its own would be a tick late after a jump to another place.
		var body: Node3D = get_parent() as Node3D
		var eye: Vector3 = cockpit_eye.global_position
		if body != null:
			eye = body.get_global_transform_interpolated() * body.to_local(eye)
		var seen: Vector3 = cam.get_global_transform_interpolated().origin if cam.is_physics_interpolated() else cam.global_position
		set_cockpit_view(eye.distance_to(seen) < (COCKPIT_LEAVE if cockpit_view else COCKPIT_RADIUS))


## The body reflects and is lit by the road under it. Same estimate as CarVisual's, redone only when sun or sky change.
func _measure_ground_light() -> void:
	if not is_instance_valid(_sun) or not _sun.is_inside_tree() or _sun.get_world_3d() != get_world_3d(): # the next world may be loaded, with a sun of its own
		_sun = null
		var found: Array[Node] = get_tree().root.find_children("*", "DirectionalLight3D", true, false)
		for n in found:
			if (n as DirectionalLight3D).get_world_3d() == get_world_3d():
				_sun = n
				break
	var w: World3D = get_world_3d()
	var cam: Camera3D = get_viewport().get_camera_3d()
	var e: Environment = cam.environment if cam != null and cam.environment != null else w.environment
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
	var inside: Color = Color(0.0, 0.0, 0.0)
	if _sun != null:
		light = _sun.light_color.srgb_to_linear() * (up * power)
		inside = _sun.light_color.srgb_to_linear() * (maxf(up, 0.35 * smoothstep(0.0, 0.08, up)) * power)      # a low sun shines in through the glass
	if e != null and e.sky != null:
		var img: Image = RenderingServer.environment_bake_panorama(e.get_rid(), true, Vector2i(16, 8))
		if img != null and not img.is_empty():
			var sky_up: Color = img.get_pixel(8, 0)      # irradiance straight up
			var side: Color = (img.get_pixel(0, 3) + img.get_pixel(4, 3) + img.get_pixel(8, 3) + img.get_pixel(12, 3)) * 0.25
			light += sky_up
			inside += Color(maxf(sky_up.r, side.r), maxf(sky_up.g, side.g), maxf(sky_up.b, side.b))
	elif e != null:
		var amb: Color = e.ambient_light_color.srgb_to_linear() * e.ambient_light_energy
		light += amb
		inside += amb
	set_ground_light(light)
	# The driver's eye adapts to the cabin: dim scenes are lifted most of the way to a steady level, whatever the world's exposure.
	var cabin: Vector3 = Vector3(inside.r, inside.g, inside.b) * 0.17
	var seen: float = cabin.dot(Vector3(0.2126, 0.7152, 0.0722)) * (e.tonemap_exposure if e != null else 1.0)
	_m_cockpit.set_shader_parameter(&"cabin_light", cabin * clampf(pow(CABIN_LEVEL / maxf(seen, 0.001), 0.8), 1.0, 3.0))


func _pose_wheel(i: int, steer: float, spin: float) -> void:
	# the mesh is a left wheel (face at -X); right wheels are the same mesh turned round
	var right: bool = i & 1 == 1
	var b: Basis = Basis(Vector3.UP, -steer) * Basis(Vector3.RIGHT, -spin)
	var hub: Vector3 = _hubs[i]
	_wheels.multimesh.set_instance_transform(i, Transform3D(b * _flip if right else b, hub))
	# the arms lean with the wheel: a shear keeps upper and lower arm parallel and stretches the spring with them
	var side: float = 1.0 if right else -1.0
	var wide: float = (absf(hub.x) - _arm_x) / 0.56
	var lean: Basis = Basis(Vector3(side * wide, (hub.y - _radius) / ARM_REACH, 0.0), Vector3.UP, Vector3(0.0, 0.0, side))
	_arms.multimesh.set_instance_transform(i, Transform3D(lean, Vector3(side * _arm_x, _radius, hub.z)))


func _set_rear_lamps(brake: float, reverse: float) -> void:
	if brake != _brake_shown:
		_brake_shown = brake
		_m_lights.set_shader_parameter(&"brake", brake)
		_m_flare.set_shader_parameter(&"tail", 0.3 + 0.7 * brake)
	if reverse != _reverse_shown:
		_reverse_shown = reverse
		_m_lights.set_shader_parameter(&"reverse", reverse)


func _pose_contact(ws: Array[WheelState]) -> void:
	# lie on the ground under the tyres, whatever the body is doing; fade out when airborne
	var grounded: int = 0
	var up: Vector3 = Vector3.ZERO
	var c: Vector3 = Vector3.ZERO
	for w: WheelState in ws:
		if w.grounded:
			grounded += 1
			up += w.normal
			c += w.contact
	if grounded < 2 or up.length_squared() < 0.01:
		_contact.visible = false
		return
	_contact.visible = true
	up = up.normalized()
	var g: Transform3D = global_transform
	var fwd: Vector3 = -g.basis.z
	var plane: Plane = Plane(up, c / float(grounded))
	var origin: Vector3 = plane.project(g.origin) + up * 0.012
	var right: Vector3 = fwd.cross(up).normalized()
	_contact.global_transform = Transform3D(Basis(right, up, up.cross(right) * -1.0), origin)


func _load_dims() -> void:
	var f: FileAccess = FileAccess.open(DIMS_PATH, FileAccess.READ)
	if f != null:
		var d: Variant = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			dims = d
	var half: float = float(dims.get("wheelbase", 2.8)) * 0.5
	var tf: float = float(dims.get("track_front", 1.84)) * 0.5
	var tr: float = float(dims.get("track_rear", 1.92)) * 0.5
	_radius = float(dims.get("radius_front", 0.46))
	_arm_x = float(dims.get("arm_x", 0.36))
	_hubs = PackedVector3Array([Vector3(-tf, _radius, -half), Vector3(tf, _radius, -half), Vector3(-tr, _radius, half), Vector3(tr, _radius, half)])
	var ax: Array = dims.get("steer_axis", [0.0, 0.407, 0.914])
	_steer_axis = Vector3(ax[0], ax[1], ax[2]).normalized()


func _mat(path: String) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(path)
	return m


func _make_materials() -> void:
	_m_paint = _mat("res://buggy/shaders/paint.gdshader")
	_m_paint.set_shader_parameter(&"body_tex", load("res://buggy/tex_body.png"))
	_m_paint.set_shader_parameter(&"digit_tex", load("res://buggy/tex_digits.png"))
	_m_trim = _mat("res://buggy/shaders/trim.gdshader")
	_m_glass = _mat("res://car/shaders/glass.gdshader")
	_m_glass.set_shader_parameter(&"density", 0.45)
	_m_lights = _mat("res://buggy/shaders/lights.gdshader")
	_m_interior = _mat("res://buggy/shaders/interior.gdshader")
	_m_cockpit = _mat("res://buggy/shaders/cockpit.gdshader")
	_m_display = _mat("res://car/shaders/display.gdshader")
	_m_wheel = _mat("res://buggy/shaders/wheel.gdshader")
	_m_flag = _mat("res://buggy/shaders/flag.gdshader")
	_m_flare = _mat("res://car/shaders/flare.gdshader")
	_m_flare.set_shader_parameter(&"head", 1.0)
	_m_contact = _mat("res://car/shaders/contact.gdshader")
	_m_contact.set_shader_parameter(&"tex", load("res://buggy/tex_contact.png"))
	_m_contact.render_priority = -1
	var worn: Texture2D = load("res://buggy/tex_wear.png")
	for m: ShaderMaterial in [_m_paint, _m_trim, _m_wheel, _m_interior, _m_cockpit, _m_flag]:
		m.set_shader_parameter(&"wear_tex", worn)
	_m_dirty = [_m_paint, _m_trim, _m_glass, _m_lights, _m_wheel]
	_m_grounded = [_m_paint, _m_trim, _m_glass, _m_wheel, _m_interior, _m_flag]
	var mask: Texture2D = load("res://car/tex_dirt.res")
	var half: float = float(dims.get("wheelbase", 2.8)) * 0.5
	for m: ShaderMaterial in _m_dirty:
		m.set_shader_parameter(&"dirt_tex", mask)
		m.set_shader_parameter(&"dirt_axles", Vector2(-half, half))
		m.set_shader_parameter(&"dirt_zone", Vector4(0.45, 1.20, 1.0, 2.1))


func _apply_palette(p: Dictionary) -> void:
	# rgb is linear here, w = roughness; then metalness, rust, heat tint. Order matches P and I in buggy/src/make_buggy.py
	var tube: Color = (p.t as Color).srgb_to_linear()
	var spring: Color = (p.s as Color).srgb_to_linear()
	var none: Vector4 = Vector4.ZERO
	var pal: Array[Vector4] = [
		Vector4(0.026, 0.026, 0.027, 0.62), Vector4(0.010, 0.010, 0.011, 0.28), Vector4(0.24, 0.235, 0.225, 0.48), Vector4(0.007, 0.007, 0.007, 0.75),
		Vector4(0.60, 0.595, 0.58, 0.16), Vector4(0.75, 0.77, 0.80, 0.04), Vector4(0.012, 0.012, 0.012, 0.75), Vector4(0.009, 0.009, 0.009, 0.95),
		Vector4(0.58, 0.55, 0.45, 0.5), Vector4(0.02, 0.02, 0.022, 0.5), Vector4(0.36, 0.36, 0.35, 0.42), Vector4(spring.r, spring.g, spring.b, 0.42),
		Vector4(tube.r, tube.g, tube.b, 0.50), Vector4(0.30, 0.255, 0.215, 0.38), Vector4(0.62, 0.33, 0.015, 0.7), Vector4(0.20, 0.155, 0.09, 0.9)]
	var more: Array[Vector4] = [
		none, none, Vector4(0.85, 0.75, 0.2, 0.0), none, Vector4(1.0, 0.50, 0.0, 0.0), Vector4(1.0, 0.0, 0.0, 0.0), none, none,
		Vector4(0.0, 0.25, 0.0, 0.0), none, Vector4(0.8, 0.10, 0.0, 0.0), Vector4(0.0, 0.30, 0.0, 0.0),
		Vector4(0.0, 0.55, 0.0, 0.0), Vector4(0.90, 0.62, 1.0, 0.0), none, none]
	_m_trim.set_shader_parameter(&"pal", pal)
	_m_trim.set_shader_parameter(&"pal_m", more)
	var skin: Color = (p.c as Color).srgb_to_linear()
	var ins: Array[Vector4] = [
		Vector4(0.040, 0.041, 0.043, 0.6), Vector4(0.010, 0.010, 0.011, 0.15), Vector4(0.42, 0.42, 0.42, 0.35), Vector4(0.050, 0.050, 0.054, 0.9),
		Vector4(spring.r * 0.8, spring.g * 0.8, spring.b * 0.8, 0.8), Vector4(skin.r * 0.55 + 0.02, skin.g * 0.55 + 0.02, skin.b * 0.55 + 0.02, 0.6), Vector4(0.45, 0.45, 0.45, 0.42), Vector4(0.42, 0.37, 0.28, 0.9),
		Vector4(0.50, 0.47, 0.40, 0.35), Vector4(0.008, 0.008, 0.012, 0.08), Vector4(tube.r * 0.8 + 0.02, tube.g * 0.8 + 0.02, tube.b * 0.8 + 0.02, 0.5), Vector4(0.13, 0.125, 0.115, 0.6),
		Vector4(0.020, 0.020, 0.021, 0.7), Vector4(0.16, 0.155, 0.145, 0.65), Vector4(0.72, 0.70, 0.64, 0.5), Vector4(0.45, 0.02, 0.012, 0.45)]
	var ins_m: PackedFloat32Array = [0.0, 0.0, 0.9, 0.0, 0.0, 0.0, 0.8, 0.0, 0.0, 0.0, 0.0, 0.3, 0.0, 0.0, 0.0, 0.0]
	for m: ShaderMaterial in [_m_interior, _m_cockpit]:
		m.set_shader_parameter(&"pal", ins)
		m.set_shader_parameter(&"pal_m", ins_m)


func _setup(m: GeometryInstance3D, n: String) -> void:
	m.name = n
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# posed every rendered frame, so the engine must not interpolate it again
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(m)


func _mesh_node(n: String) -> MeshInstance3D:
	var m: MeshInstance3D = MeshInstance3D.new()
	_setup(m, n)
	return m


func _four(n: String) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = 4
	var mi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3(-1.3, -0.3, -2.1), Vector3(2.6, 1.7, 4.2))
	_setup(mi, n)
	return mi


func _make_nodes() -> void:
	_body = _mesh_node("Body")
	_interior = _mesh_node("Interior")
	_steering = _mesh_node("Steering")
	_cockpit = _mesh_node("Cockpit")
	_cockpit.visible = false
	_arms = _four("Arms")
	_wheels = _four("Wheels")
	_flag = _mesh_node("Flag")
	_flag.custom_aabb = AABB(Vector3(-1.7, 1.0, 1.5), Vector3(1.9, 2.2, 1.8))
	# one simplified, slightly shrunk caster for the whole buggy: a single draw per shadow split
	var caster: MeshInstance3D = _mesh_node("ShadowProxy")
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var sr: Node = (load("res://buggy/buggy_shadow.glb") as PackedScene).instantiate()
	caster.mesh = _mesh_of(sr, "ShadowProxy")
	sr.free()
	_contact = _mesh_node("ContactShadow")
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(3.4, 6.2)
	pm.material = _m_contact
	_contact.mesh = pm
	_contact.position.y = 0.012
	_flares = _mesh_node("Flares")
	_flares.mesh = _flare_mesh()
	_flares.material_override = _m_flare
	_flares.custom_aabb = AABB(Vector3(-2.0, 0.0, -3.0), Vector3(4.0, 2.5, 6.0))
	add_child(_flames)
	_flames.setup(EXHAUSTS)
	_glow = OmniLight3D.new()
	_glow.name = "NightGlow"
	_glow.position = Vector3(1.0, 3.6, 4.4)
	_glow.omni_range = 7.5
	_glow.light_color = Color(1.0, 0.90, 0.78)
	_glow.light_energy = 4.0
	_glow.light_specular = 0.6
	_glow.visible = false
	add_child(_glow)
	_beam = SpotLight3D.new()
	_beam.name = "Beam"
	_beam.position = Vector3(0.0, 1.85, -2.45)
	_beam.rotation.x = deg_to_rad(-7.0)
	_beam.light_color = Color(1.0, 0.93, 0.80)
	_beam.light_energy = 48.0
	_beam.spot_range = 95.0
	_beam.spot_angle = 42.0
	_beam.spot_angle_attenuation = 1.0
	_beam.spot_attenuation = 0.8
	_beam.shadow_enabled = false
	_beam.visible = false
	add_child(_beam)
	var sp: Array = dims.get("steer_pivot", [-0.35, 1.14, -0.13])
	_steering.position = Vector3(sp[0], sp[1], sp[2])


func _mesh_of(root: Node, n: String) -> Mesh:
	var m: MeshInstance3D = root.find_child(n) as MeshInstance3D
	return m.mesh if m != null else null


func _dress(target: MeshInstance3D, root: Node, n: String, cockpit: bool = false) -> void:
	var mesh: Mesh = _mesh_of(root, n)
	target.mesh = mesh
	if mesh == null:            # Low has no hand wheel of its own
		return
	for s: int in mesh.get_surface_count():
		var use: Material = null
		match mesh.surface_get_material(s).resource_name:
			"paint": use = _m_paint
			"trim": use = _m_trim
			"glass": use = _m_glass
			"light": use = _m_lights
			"interior": use = _m_cockpit if cockpit else _m_interior
			"display": use = _m_display
			"flag": use = _m_flag
		target.set_surface_override_material(s, use)


func _flare_mesh() -> ArrayMesh:
	var pts: Array[Vector3] = [Vector3(-0.46, 0.985, -2.34), Vector3(0.46, 0.985, -2.34), Vector3(-0.27, 1.72, -0.24), Vector3(0.27, 1.72, -0.24), Vector3(-0.48, 1.03, 2.24), Vector3(0.48, 1.03, 2.24)]
	var corner: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var c: PackedColorArray = PackedColorArray()
	var u: PackedVector2Array = PackedVector2Array()
	for i: int in pts.size():
		for k: Vector2 in corner:
			v.append(pts[i])
			n.append(Vector3(0, 0, -1.0 if i < 4 else 1.0))
			c.append(Color(1.0, 0.86, 0.62) if i < 4 else Color(1.0, 0.04, 0.02))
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
