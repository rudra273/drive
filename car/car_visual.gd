class_name CarVisual
extends Node3D
## The hero car. Works on its own (showroom) or driven by a Vehicle through update_from().
## Parent it to the vehicle with an identity transform: origin on the ground, midway between the axles, front -Z.

enum Tier { LOW, MEDIUM, HIGH }

## Tail pipes of car/src/prepare_car.py, body space: where nitro flames start.
const EXHAUSTS: Array[Vector3] = [Vector3(-0.40, 0.205, 2.0), Vector3(-0.29, 0.205, 2.0), Vector3(0.29, 0.205, 2.0), Vector3(0.40, 0.205, 2.0)]
const Flames := preload("res://game/fx/exhaust_flames.gd")
const DIMS_PATH: String = "res://car/car_dims.json"
const MODELS: Array[String] = ["res://car/car_low.glb", "res://car/car_medium.glb", "res://car/car_high.glb"]
const STEER_RATIO: float = 7.5          # hand-wheel angle shown per road-wheel angle
const COCKPIT_RADIUS: float = 0.55      # a camera this close to cockpit_eye switches to the detailed interior
const CABIN_LEVEL: float = 0.22         # exposed light level the driver's eye adapts towards inside the cabin
const COCKPIT_LEAVE: float = 0.75       # and back again beyond this, so it cannot flicker at the edge

## n name, c paint, f grazing colour, m metalness, r roughness, k clear coat, l flake, s stripe, sc stripe colour, i interior accent, b caliper
const PAINTS: Array[Dictionary] = [
	{n = "Carmine Candy", c = Color("9c0410"), f = Color("33000a"), m = 0.62, r = 0.36, k = 1.0, l = 0.8, s = 0.0, sc = Color.BLACK, i = Color("6e0d10"), b = Color("d8b400")},
	{n = "Azure Pearl", c = Color("0a4fae"), f = Color("0c1f78"), m = 0.62, r = 0.36, k = 1.0, l = 0.8, s = 0.0, sc = Color.BLACK, i = Color("16305e"), b = Color("c41212")},
	{n = "Liquid Silver", c = Color("8f959c"), f = Color("5b636d"), m = 0.9, r = 0.34, k = 1.0, l = 0.5, s = 0.0, sc = Color.BLACK, i = Color("6e0d10"), b = Color("c41212")},
	{n = "Solar Orange", c = Color("c84a08"), f = Color("7a2404"), m = 0.40, r = 0.40, k = 1.0, l = 0.7, s = 0.0, sc = Color.BLACK, i = Color("8a3a08"), b = Color("1a1a1c")},
	{n = "Glacier White", c = Color("a9adb2"), f = Color("8f9aaa"), m = 0.05, r = 0.45, k = 1.0, l = 0.12, s = 1.0, sc = Color("0b2f73"), i = Color("16305e"), b = Color("0f55c9")},
	{n = "Racing Green", c = Color("0a4a2c"), f = Color("02180f"), m = 0.55, r = 0.36, k = 1.0, l = 0.8, s = 0.0, sc = Color.BLACK, i = Color("7a4a22"), b = Color("d8b400")},
	{n = "Midnight Black", c = Color("0b0c10"), f = Color("05060a"), m = 0.35, r = 0.34, k = 1.0, l = 0.9, s = 0.0, sc = Color.BLACK, i = Color("6e0d10"), b = Color("c41212")},
	{n = "Matte Graphite", c = Color("3f444b"), f = Color("2b2f35"), m = 0.55, r = 0.56, k = 0.0, l = 0.0, s = 0.0, sc = Color.BLACK, i = Color("8a3a08"), b = Color("e2560a")},
	{n = "Sunburst Yellow", c = Color("d69a08"), f = Color("8f5a00"), m = 0.25, r = 0.40, k = 1.0, l = 0.5, s = 0.0, sc = Color.BLACK, i = Color("3a3a3c"), b = Color("1a1a1c")},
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
var _beam: SpotLight3D
var _glow: OmniLight3D ## street and moon light on the bodywork at night, which is otherwise nearly black
var _wheels: Array[MeshInstance3D] = []
var _calipers: Array[MeshInstance3D] = []
var _hubs: PackedVector3Array = PackedVector3Array()
var _blur: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _heat: PackedFloat32Array = [0.0, 0.0]
var _radius: float = 0.38
var _steer_axis: Vector3 = Vector3(0.0, 0.369, 0.929)

var _m_paint: ShaderMaterial
var _m_carbon: ShaderMaterial
var _m_trim: ShaderMaterial
var _m_interior: ShaderMaterial ## the trim shader for what is behind the glass, where no dirt lands
var _flames: Flames = Flames.new()
var _m_cockpit: ShaderMaterial
var _m_glass: ShaderMaterial
var _m_lights: ShaderMaterial
var _m_display: ShaderMaterial
var _m_flare: ShaderMaterial
var _m_contact: ShaderMaterial
var _m_wheels: Array[ShaderMaterial] = []
var _m_dirty: Array[ShaderMaterial] = []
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
	_m_paint.set_shader_parameter(&"flop_color", p.f)
	_m_paint.set_shader_parameter(&"metal", p.m)
	_m_paint.set_shader_parameter(&"rough", p.r)
	_m_paint.set_shader_parameter(&"coat", p.k)
	_m_paint.set_shader_parameter(&"flake", p.l)
	_m_paint.set_shader_parameter(&"stripe", p.s)
	_m_paint.set_shader_parameter(&"stripe_color", p.sc)
	_apply_palette(p.i, p.b)


## 0 clean .. 1 filthy. Cheap to call every frame: small changes are held back until they show.
func set_dirt(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	if absf(amount - dirt) < 0.004 and (amount > 0.0 or dirt == 0.0):
		return
	dirt = amount
	for m: ShaderMaterial in _m_dirty:
		m.set_shader_parameter(&"dirt", dirt)


## Colour of the local ground, as seen on the car.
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
	_m_paint.shader = load("res://car/shaders/paint_low.gdshader" if t == Tier.LOW else "res://car/shaders/paint.gdshader")
	_dress(_body, root, "Body")
	_dress(_interior, root, "Interior")
	if not cockpit_view:
		_dress(_steering, root, "Steering")
	for i: int in 4:
		_dress(_wheels[i], root, "Wheel", _m_wheels[i])
	for c: MeshInstance3D in _calipers:
		_dress(c, root, "CaliperL")
	root.free()
	_update_beam()


func set_night(on: bool) -> void:
	if _glow != null:
		_glow.visible = on

func set_headlights(on: bool) -> void:
	headlights = on
	if _m_lights == null:
		return
	_m_lights.set_shader_parameter(&"head", 1.0 if on else 0.0)
	_m_lights.set_shader_parameter(&"tail", 1.0 if on else 0.0)
	_m_paint.set_shader_parameter(&"tail", 1.0 if on else 0.0)
	_flares.visible = on
	_brake_shown = -1.0
	_set_rear_lamps(_brake_level, maxf(_reverse_shown, 0.0))
	_update_beam()


## Shows the full-detail interior instead of the one meant to be seen through the windows.
func set_cockpit_view(on: bool) -> void:
	if on == cockpit_view or _body == null:
		return
	cockpit_view = on
	var root: Node = (load("res://car/car_cockpit.glb" if on else MODELS[tier]) as PackedScene).instantiate()
	if on:
		if _cockpit.mesh == null:
			_dress(_cockpit, root, "Cockpit", null, true)
		_dress(_steering, root, "SteeringHi", null, true)
	else:
		_dress(_steering, root, "Steering")
	root.free()
	_cockpit.visible = on
	_interior.visible = not on


## Poses the car from the physics state. Call once per rendered frame.
func update_from(v: Vehicle, delta: float) -> void:
	if _body == null or v == null:
		return
	var ws: Array[WheelState] = v.wheels
	if ws.size() < 4:
		return
	for i: int in 4:
		var w: WheelState = ws[i]
		_hubs[i] = w.hub_local
		_blur[i] = lerpf(_blur[i], smoothstep(24.0, 80.0, absf(w.omega)), 1.0 - exp(-delta * 10.0))
		_pose_wheel(i, w.steer, w.spin)
		_m_wheels[i].set_shader_parameter(&"blur", _blur[i])
	var kmh_part: float = clampf(absf(v.speed) / 45.0, 0.0, 1.0)
	for a: int in 2:
		var gain: float = v.brake * kmh_part * (0.55 if a == 0 else 0.3)
		_heat[a] = clampf(_heat[a] + (gain - _heat[a] * (0.12 + absf(v.speed) * 0.004)) * delta, 0.0, 1.0)
		var glow: float = smoothstep(0.45, 1.0, _heat[a]) * 1.2
		_m_wheels[a * 2].set_shader_parameter(&"disc_heat", glow)
		_m_wheels[a * 2 + 1].set_shader_parameter(&"disc_heat", glow)
	_steering.basis = Basis(_steer_axis, -v.steer_angle * STEER_RATIO)
	_brake_level = move_toward(_brake_level, 1.0 if v.brake > 0.03 else 0.0, delta * 14.0)
	_set_rear_lamps(_brake_level, 1.0 if v.gear < 0 else 0.0)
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
	for i: int in 4:
		_pose_wheel(i, steer if i < 2 else 0.0, spin)
	_steering.basis = Basis(_steer_axis, -steer * STEER_RATIO)
	_set_rear_lamps(brake, 0.0)


## For the showroom and tests: 0 = sharp spokes, 1 = fully blurred.
func set_wheel_blur(b: float) -> void:
	for m: ShaderMaterial in _m_wheels:
		m.set_shader_parameter(&"blur", b)


# --------------------------------------------------------------- internals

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


## The body reflects and is lit by the road under it. Estimates that light from the scene's sun and sky, only when they change.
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


## Call after switching time of day to skip the half-second poll.
func refresh_ground_light() -> void:
	_light_timer = 0.0
	_light_again = 3


## light = what a white, upward-facing surface next to the car would look like (linear).
func set_ground_light(light: Color) -> void:
	var g: Vector3 = Vector3(light.r, light.g, light.b) * 0.17
	for m: ShaderMaterial in [_m_paint, _m_carbon, _m_trim, _m_interior, _m_cockpit, _m_glass] + _m_wheels:
		m.set_shader_parameter(&"ground_light", g)


func _pose_wheel(i: int, steer: float, spin: float) -> void:
	# the mesh is a left wheel (face at -X); right wheels are the same mesh turned round
	var left: bool = i % 2 == 0
	var sb: Basis = Basis(Vector3.UP, -steer)
	var b: Basis = sb * Basis(Vector3.RIGHT, -spin)
	_wheels[i].transform = Transform3D(b if left else b * _flip, _hubs[i])
	if i < 2:
		# mirrored rather than turned, so the right caliper also trails its axle
		_calipers[i].transform = Transform3D(sb if left else sb * Basis.from_scale(Vector3(-1.0, 1.0, 1.0)), _hubs[i])


func _set_rear_lamps(brake: float, reverse: float) -> void:
	if brake != _brake_shown:
		_brake_shown = brake
		_m_lights.set_shader_parameter(&"brake", brake)
		_m_paint.set_shader_parameter(&"brake", brake)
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


func _update_beam() -> void:
	if _beam != null:
		_beam.visible = headlights


func _load_dims() -> void:
	var f: FileAccess = FileAccess.open(DIMS_PATH, FileAccess.READ)
	if f != null:
		var d: Variant = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			dims = d
	var half: float = float(dims.get("wheelbase", 2.7989)) * 0.5
	var tf: float = float(dims.get("track_front", 1.8144)) * 0.5
	var tr: float = float(dims.get("track_rear", 1.8275)) * 0.5
	_radius = float(dims.get("radius_front", 0.38))
	_hubs = PackedVector3Array([Vector3(-tf, _radius, -half), Vector3(tf, _radius, -half), Vector3(-tr, _radius, half), Vector3(tr, _radius, half)])
	var ax: Array = dims.get("steer_axis", [0.0, 0.369, 0.929])
	_steer_axis = Vector3(ax[0], ax[1], ax[2]).normalized()


func _mat(path: String) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load("res://car/shaders/%s.gdshader" % path)
	return m


func _make_materials() -> void:
	_m_paint = _mat("paint")
	_m_carbon = _mat("carbon")
	_m_trim = _mat("trim")
	_m_interior = _mat("trim")
	_m_cockpit = _mat("cockpit")
	_m_glass = _mat("glass")
	_m_lights = _mat("lights")
	_m_display = _mat("display")
	_m_flare = _mat("flare")
	_m_flare.set_shader_parameter(&"head", 1.0)
	_m_contact = _mat("contact")
	_m_contact.set_shader_parameter(&"tex", load("res://car/tex_contact.png"))
	_m_contact.render_priority = -1
	var tyre: Texture2D = load("res://car/tex_tyre.png")
	for i: int in 4:
		var m: ShaderMaterial = _mat("wheel")
		m.set_shader_parameter(&"tyre_map", tyre)
		_m_wheels.append(m)
	_m_dirty = [_m_paint, _m_carbon, _m_trim, _m_glass]
	_m_dirty.append_array(_m_wheels)
	var mask: Texture2D = load("res://car/tex_dirt.res")
	var half: float = float(dims.get("wheelbase", 2.7989)) * 0.5
	for m: ShaderMaterial in _m_dirty:
		m.set_shader_parameter(&"dirt_tex", mask)
		m.set_shader_parameter(&"dirt_axles", Vector2(-half, half))


func _apply_palette(accent: Color, caliper: Color) -> void:
	# rgb is linear here, w = roughness. Order matches P in car/src/prepare_car.py
	var a: Color = accent.srgb_to_linear()
	var c: Color = caliper.srgb_to_linear()
	var pal: Array[Vector4] = [
		Vector4(0.014, 0.014, 0.015, 0.55), Vector4(0.006, 0.006, 0.007, 0.16), Vector4(0.03, 0.03, 0.032, 0.6), Vector4(0.013, 0.013, 0.014, 0.58),
		Vector4(a.r, a.g, a.b, 0.55), Vector4(0.018, 0.018, 0.02, 0.85), Vector4(0.50, 0.51, 0.53, 0.3), Vector4(0.82, 0.84, 0.86, 0.02),
		Vector4(c.r, c.g, c.b, 0.28), Vector4(0.008, 0.008, 0.009, 0.9), Vector4(0.01, 0.01, 0.01, 0.7), Vector4(0.01, 0.01, 0.011, 0.4),
		Vector4(0.55, 0.56, 0.58, 0.25), Vector4(0.02, 0.02, 0.022, 0.6), Vector4(0.022, 0.023, 0.025, 0.4), Vector4(0.02, 0.02, 0.02, 0.5)]
	var metal: PackedFloat32Array = [0.0, 0.0, 0.5, 0.0, 0.0, 0.0, 1.0, 1.0, 0.15, 0.0, 0.0, 0.0, 1.0, 0.0, 0.35, 0.0]
	for m: ShaderMaterial in [_m_trim, _m_interior]:
		m.set_shader_parameter(&"pal", pal)
		m.set_shader_parameter(&"pal_m", metal)
	# from the driver's seat the eye has adapted to the cabin: lighter, more clearly separated materials
	pal[0] = Vector4(0.080, 0.081, 0.086, 0.55)
	pal[1] = Vector4(0.020, 0.020, 0.022, 0.2)
	pal[3] = Vector4(0.105, 0.105, 0.108, 0.6)
	pal[4] = Vector4(a.r * 0.9 + 0.01, a.g * 0.9 + 0.01, a.b * 0.9 + 0.01, 0.55)
	pal[5] = Vector4(0.115, 0.113, 0.115, 0.9)
	pal[9] = Vector4(0.032, 0.032, 0.034, 0.9)
	pal[10] = Vector4(0.028, 0.028, 0.030, 0.7)
	pal[13] = Vector4(0.070, 0.072, 0.078, 0.35)
	_m_cockpit.set_shader_parameter(&"pal", pal)
	_m_cockpit.set_shader_parameter(&"pal_m", metal)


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
	_interior = _mesh_node("Interior")
	_steering = _mesh_node("Steering")
	_cockpit = _mesh_node("Cockpit")
	_cockpit.visible = false
	for n: String in ["FL", "FR", "RL", "RR"]:
		_wheels.append(_mesh_node("Wheel" + n))
	for n: String in ["L", "R"]:
		_calipers.append(_mesh_node("Caliper" + n))
	# one simplified, slightly shrunk caster for the whole car: a single draw per shadow split
	var caster: MeshInstance3D = _mesh_node("ShadowProxy")
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var sr: Node = (load("res://car/car_shadow.glb") as PackedScene).instantiate()
	caster.mesh = (sr.find_child("ShadowProxy") as MeshInstance3D).mesh
	sr.free()
	_contact = _mesh_node("ContactShadow")
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(3.2, 6.2)
	pm.material = _m_contact
	_contact.mesh = pm
	_contact.position.y = 0.012
	_flares = _mesh_node("Flares")
	_flares.mesh = _flare_mesh()
	_flares.material_override = _m_flare
	_flares.custom_aabb = AABB(Vector3(-2.0, 0.0, -3.0), Vector3(4.0, 2.0, 6.0))
	add_child(_flames)
	_flames.setup(EXHAUSTS)
	_glow = OmniLight3D.new()
	_glow.name = "NightGlow"
	_glow.position = Vector3(0.6, 3.0, 4.6)
	_glow.omni_range = 7.0
	_glow.light_color = Color(1.0, 0.90, 0.78)
	_glow.light_energy = 4.0
	_glow.light_specular = 0.6
	_glow.visible = false
	add_child(_glow)
	_beam = SpotLight3D.new()
	_beam.name = "Beam"
	_beam.position = Vector3(0.0, 1.35, -2.45)
	_beam.rotation.x = deg_to_rad(-7.0)
	_beam.light_color = Color(0.92, 0.96, 1.0)
	_beam.light_energy = 45.0
	_beam.spot_range = 90.0
	_beam.spot_angle = 38.0
	_beam.spot_angle_attenuation = 0.7
	_beam.spot_attenuation = 0.8
	_beam.shadow_enabled = false
	_beam.visible = false
	add_child(_beam)
	var sp: Array = dims.get("steer_pivot", [0.0, 0.5513, -1.0772])
	_steering.position = Vector3(sp[0], sp[1], sp[2])


func _dress(target: MeshInstance3D, root: Node, n: String, all: Material = null, cockpit: bool = false) -> void:
	var mesh: Mesh = (root.find_child(n) as MeshInstance3D).mesh
	target.mesh = mesh
	for s: int in mesh.get_surface_count():
		var use: Material = all
		if use == null:
			match mesh.surface_get_material(s).resource_name:
				"paint": use = _m_paint
				"accent": use = _m_carbon
				"trim": use = _m_trim
				"interior": use = _m_cockpit if cockpit else _m_interior
				"glass": use = _m_glass
				"light": use = _m_lights
				"display": use = _m_display
		target.set_surface_override_material(s, use)


func _flare_mesh() -> ArrayMesh:
	var pts: Array[Vector3] = [Vector3(-0.60, 0.68, -2.15), Vector3(0.60, 0.68, -2.15), Vector3(-0.46, 0.97, 1.68), Vector3(0.46, 0.97, 1.68)]
	var corner: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var c: PackedColorArray = PackedColorArray()
	var u: PackedVector2Array = PackedVector2Array()
	for i: int in 4:
		for k: Vector2 in corner:
			v.append(pts[i])
			n.append(Vector3(0, 0, -1.0 if i < 2 else 1.0))
			c.append(Color(0.8, 0.9, 1.0) if i < 2 else Color(1.0, 0.04, 0.02))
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
