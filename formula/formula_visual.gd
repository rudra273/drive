class_name FormulaVisual
extends Node3D
## Formula GP open-wheel single-seater. Implements the full CarVisual public contract.
## Origin on the ground midway between axles, front -Z. Four exposed 18-inch slick wheels (wider at the rear)
## and four double-wishbone pushrod suspension assemblies drawn in two MultiMesh calls.

enum Tier { LOW, MEDIUM, HIGH }

## Central megaphone exhaust under the rear wing: nitro/ERS afterburner plume starts here.
const EXHAUSTS: Array[Vector3] = [Vector3(0.0, 0.425, 2.34)]
const Flames := preload("res://game/fx/exhaust_flames.gd")
const DIMS_PATH: String = "res://formula/formula_dims.json"
const MODELS: Array[String] = ["res://formula/formula_low.glb", "res://formula/formula_medium.glb", "res://formula/formula_high.glb"]
const COCKPIT_MODEL: String = "res://formula/formula_cockpit.glb"
const STEER_RATIO: float = 4.2          # direct F1 lock-to-lock ratio (~360 deg total)
const COCKPIT_RADIUS: float = 0.52
const COCKPIT_LEAVE: float = 0.72
const CABIN_LEVEL: float = 0.22
const ARM_REACH: float = 0.56
## Fastest a wheel is shown turning, rad/s. Really fast wheels jump so far between two frames that they seem to stand still or run backwards.
const SHOWN_SPIN: float = 16.0

## 8 fictional Grand Prix team liveries:
## n name, c primary paint, f grazing flop, a wing/stripe accent, num race number, m metalness, r roughness, k coat, l flake, b tyre compound band, h helmet
const PAINTS: Array[Dictionary] = [
	{n = "Scuderia Corso", c = Color("b50912"), f = Color("420006"), a = Color("ecebe6"), num = 16, m = 0.48, r = 0.34, k = 1.0, l = 0.65, b = Color("e01e1a"), h = Color("c81018")},
	{n = "Silver Arrow", c = Color("8b939b"), f = Color("48505a"), a = Color("00b89c"), num = 44, m = 0.90, r = 0.30, k = 1.0, l = 0.55, b = Color("e8b818"), h = Color("00b89c")},
	{n = "Papaya Apex", c = Color("e06208"), f = Color("7c2802"), a = Color("191c22"), num = 4, m = 0.35, r = 0.38, k = 1.0, l = 0.50, b = Color("e01e1a"), h = Color("e8680a")},
	{n = "Midnight Cobalt", c = Color("111b3a"), f = Color("060a18"), a = Color("e6b412"), num = 1, m = 0.45, r = 0.48, k = 0.25, l = 0.20, b = Color("e01e1a"), h = Color("d81e1e")},
	{n = "Emerald Works", c = Color("064b3b"), f = Color("021e17"), a = Color("b8dc18"), num = 14, m = 0.68, r = 0.33, k = 1.0, l = 0.85, b = Color("e8e6e0"), h = Color("0a5c48")},
	{n = "Bleu Vitesse", c = Color("0b4da8"), f = Color("051c58"), a = Color("e84a8a"), num = 10, m = 0.64, r = 0.34, k = 1.0, l = 0.75, b = Color("e8b818"), h = Color("1258bd")},
	{n = "Monza Gold", c = Color("121316"), f = Color("060709"), a = Color("cfa234"), num = 7, m = 0.40, r = 0.32, k = 1.0, l = 0.60, b = Color("e8b818"), h = Color("cfa234")},
	{n = "Glacier Chrono", c = Color("cfd4da"), f = Color("99a3b0"), a = Color("c21422"), num = 22, m = 0.15, r = 0.40, k = 1.0, l = 0.25, b = Color("e01e1a"), h = Color("eceef2")},
]

@onready var cockpit_eye: Marker3D = $CockpitEye
@onready var hood_eye: Marker3D = $HoodEye

@export var auto_cockpit: bool = true

var dims: Dictionary = {}
var paint_index: int = 0
var tier: int = -1
var headlights: bool = false
var cockpit_view: bool = false
var dirt: float = 0.0

var _body: MeshInstance3D
var _interior: MeshInstance3D
var _steering: MeshInstance3D
var _cockpit: MeshInstance3D
var _contact: MeshInstance3D
var _flares: MeshInstance3D
var _wheels: MultiMeshInstance3D
var _arms: MultiMeshInstance3D
var _beam: SpotLight3D
var _glow: OmniLight3D
var _flames: Flames = Flames.new()

var _hubs: PackedVector3Array = PackedVector3Array()
var _blur: float = 0.0
var _shown: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _heat: float = 0.0
var _pulse: float = 0.0
var _radius: float = 0.36
var _arm_x: float = 0.26
var _steer_axis: Vector3 = Vector3(0.0, 0.309, 0.9511)

var _m_paint: ShaderMaterial
var _m_carbon: ShaderMaterial
var _m_trim: ShaderMaterial
var _m_interior: ShaderMaterial
var _m_cockpit: ShaderMaterial
var _m_glass: ShaderMaterial
var _m_lights: ShaderMaterial
var _m_display: ShaderMaterial
var _m_wheel: ShaderMaterial
var _m_flare: ShaderMaterial
var _m_contact: ShaderMaterial
var _m_dirty: Array[ShaderMaterial] = []
var _m_grounded: Array[ShaderMaterial] = []

var _brake_shown: float = -1.0
var _reverse_shown: float = -1.0
var _brake_level: float = 0.0
var _harvest: bool = false
var _display_timer: float = 0.0
var _light_timer: float = 0.0
var _light_again: int = 0
var _light_key: Vector4 = Vector4(-1.0, 0.0, 0.0, 0.0)
var _sun: DirectionalLight3D
var _flip: Basis = Basis(Vector3.UP, PI)


func _ready() -> void:
	process_priority = 200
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
	_m_paint.set_shader_parameter(&"accent_color", p.a)
	_m_paint.set_shader_parameter(&"number", float(p.num))
	_m_paint.set_shader_parameter(&"metal", p.m)
	_m_paint.set_shader_parameter(&"rough", p.r)
	_m_paint.set_shader_parameter(&"coat", p.k)
	_m_paint.set_shader_parameter(&"flake", p.l)
	_m_wheel.set_shader_parameter(&"band_color", p.b)
	_apply_palette(p.a, p.h)


func set_dirt(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	if absf(amount - dirt) < 0.004 and (amount > 0.0 or dirt == 0.0):
		return
	dirt = amount
	for m: ShaderMaterial in _m_dirty:
		m.set_shader_parameter(&"dirt", dirt)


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
	_m_paint.shader = load("res://formula/shaders/paint_low.gdshader" if t == Tier.LOW else "res://formula/shaders/paint.gdshader")
	_dress(_body, root, "Body")
	_dress(_interior, root, "Interior")
	if not cockpit_view:
		_dress(_steering, root, "Steering")
	_wheels.multimesh.mesh = _mesh_of(root, "Wheel")
	_wheels.material_override = _m_wheel
	_arms.multimesh.mesh = _mesh_of(root, "Arm")
	_arms.material_override = _m_carbon
	root.free()


func set_night(on: bool) -> void:
	if _glow != null:
		_glow.visible = on


func set_headlights(on: bool) -> void:
	headlights = on
	if _m_lights == null:
		return
	var k: float = 1.0 if on else 0.0
	_m_lights.set_shader_parameter(&"drl", k)
	_m_lights.set_shader_parameter(&"head", k)
	_m_lights.set_shader_parameter(&"tail", maxf(k, 0.35))
	_flares.visible = on
	_beam.visible = on
	_brake_shown = -1.0
	_set_rear_lamps(_brake_level, maxf(_reverse_shown, 0.0))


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
		_shown[i] = fmod(_shown[i] + clampf(w.omega, -SHOWN_SPIN, SHOWN_SPIN) * delta, TAU)
		_pose_wheel(i, w.steer, _shown[i])
	_blur = lerpf(_blur, smoothstep(22.0, 75.0, om), 1.0 - exp(-delta * 10.0))
	_m_wheel.set_shader_parameter(&"blur", _blur)
	var kmh_part: float = clampf(absf(v.speed) / 55.0, 0.0, 1.0)
	var gain: float = v.brake * kmh_part * 0.65
	_heat = clampf(_heat + (gain - _heat * (0.14 + absf(v.speed) * 0.005)) * delta, 0.0, 1.0)
	_m_wheel.set_shader_parameter(&"disc_heat", smoothstep(0.38, 1.0, _heat) * 1.35)
	_steering.basis = Basis(_steer_axis, -v.steer_angle * STEER_RATIO)
	# FIA central rear rain/ERS harvest blink when off-throttle at speed or braking
	_harvest = v.speed > 25.0 and v.throttle < 0.15 and v.brake < 0.05
	var blink: float = (0.5 + 0.5 * sin(_pulse * 22.0)) if _harvest else 0.0
	_brake_level = move_toward(_brake_level, 1.0 if v.brake > 0.03 else blink * 0.85, delta * 16.0)
	_set_rear_lamps(_brake_level, 1.0 if v.gear < 0 else 0.0)
	_pose_contact(ws)
	_flames.burn(v.nitro_active, delta)
	# Steering wheel LED shift display is visible in both Cockpit and T-Cam views!
	_display_timer -= delta
	_m_display.set_shader_parameter(&"rev", clampf(v.rpm / maxf(v.redline * 1.03, 1.0), 0.0, 1.0))
	if _display_timer <= 0.0:
		_display_timer = 0.08
		_m_display.set_shader_parameter(&"speed", absf(v.speed) * 3.6)
		_m_display.set_shader_parameter(&"gear", v.gear)


func prewarm_flames(on: bool) -> void:
	_flames.prewarm(on)


func pose_showroom(steer: float, spin: float, brake: float = 0.0) -> void:
	_flames.put_out()
	for i: int in 4:
		_pose_wheel(i, steer if i < 2 else 0.0, spin)
	_steering.basis = Basis(_steer_axis, -steer * STEER_RATIO)
	_set_rear_lamps(brake, 0.0)


func set_wheel_blur(b: float) -> void:
	_m_wheel.set_shader_parameter(&"blur", b)


func refresh_ground_light() -> void:
	_light_timer = 0.0
	_light_again = 3


func set_ground_light(light: Color) -> void:
	var g: Vector3 = Vector3(light.r, light.g, light.b) * 0.17
	for m: ShaderMaterial in _m_grounded:
		m.set_shader_parameter(&"ground_light", g)


# --------------------------------------------------------------- internals

func _process(delta: float) -> void:
	_pulse = fmod(_pulse + delta, TAU * 100.0)
	_light_timer -= delta
	if _light_timer <= 0.0:
		_light_timer = 0.5
		_measure_ground_light()
	if not auto_cockpit:
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		var body: Node3D = get_parent() as Node3D
		var eye: Vector3 = cockpit_eye.global_position
		if body != null:
			eye = body.get_global_transform_interpolated() * body.to_local(eye)
		var seen: Vector3 = cam.get_global_transform_interpolated().origin if cam.is_physics_interpolated() else cam.global_position
		set_cockpit_view(eye.distance_to(seen) < (COCKPIT_LEAVE if cockpit_view else COCKPIT_RADIUS))


func _measure_ground_light() -> void:
	if not is_instance_valid(_sun) or not _sun.is_inside_tree() or _sun.get_world_3d() != get_world_3d():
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
	_light_again -= 1
	_light_timer = 0.1
	var light: Color = Color(0.0, 0.0, 0.0)
	var inside: Color = Color(0.0, 0.0, 0.0)
	if _sun != null:
		light = _sun.light_color.srgb_to_linear() * (up * power)
		inside = _sun.light_color.srgb_to_linear() * (maxf(up, 0.35 * smoothstep(0.0, 0.08, up)) * power)
	if e != null and e.sky != null:
		var img: Image = RenderingServer.environment_bake_panorama(e.get_rid(), true, Vector2i(16, 8))
		if img != null and not img.is_empty():
			var sky_up: Color = img.get_pixel(8, 0)
			var side: Color = (img.get_pixel(0, 3) + img.get_pixel(4, 3) + img.get_pixel(8, 3) + img.get_pixel(12, 3)) * 0.25
			light += sky_up
			inside += Color(maxf(sky_up.r, side.r), maxf(sky_up.g, side.g), maxf(sky_up.b, side.b))
	elif e != null:
		var amb: Color = e.ambient_light_color.srgb_to_linear() * e.ambient_light_energy
		light += amb
		inside += amb
	set_ground_light(light)
	var cabin: Vector3 = Vector3(inside.r, inside.g, inside.b) * 0.17
	var seen: float = cabin.dot(Vector3(0.2126, 0.7152, 0.0722)) * (e.tonemap_exposure if e != null else 1.0)
	_m_cockpit.set_shader_parameter(&"cabin_light", cabin * clampf(pow(CABIN_LEVEL / maxf(seen, 0.001), 0.8), 1.0, 3.0))


func _pose_wheel(i: int, steer: float, spin: float) -> void:
	var right: bool = (i & 1) == 1
	var b: Basis = Basis(Vector3.UP, -steer) * Basis(Vector3.RIGHT, -spin)
	if right:
		b = b * _flip
	if i >= 2:
		# Rear F1 slicks are ~18% wider than fronts
		b = b.scaled_local(Vector3(1.18, 1.0, 1.0))
	var hub: Vector3 = _hubs[i]
	_wheels.multimesh.set_instance_transform(i, Transform3D(b, hub))
	var side: float = 1.0 if right else -1.0
	var wide: float = (absf(hub.x) - _arm_x) / ARM_REACH
	var lean: Basis = Basis(Vector3(side * wide, (hub.y - _radius) / ARM_REACH, 0.0), Vector3.UP, Vector3(0.0, 0.0, side))
	_arms.multimesh.set_instance_transform(i, Transform3D(lean, Vector3(side * _arm_x, _radius, hub.z)))


func _set_rear_lamps(brake: float, reverse: float) -> void:
	if brake != _brake_shown:
		_brake_shown = brake
		_m_lights.set_shader_parameter(&"brake", brake)
		_m_flare.set_shader_parameter(&"tail", (0.25 if headlights else 0.08) + 0.75 * brake)
	if reverse != _reverse_shown:
		_reverse_shown = reverse
		_m_lights.set_shader_parameter(&"reverse", reverse)


func _pose_contact(ws: Array[WheelState]) -> void:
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
	var half: float = float(dims.get("wheelbase", 3.40)) * 0.5
	var tf: float = float(dims.get("track_front", 1.66)) * 0.5
	var tr: float = float(dims.get("track_rear", 1.62)) * 0.5
	_radius = float(dims.get("radius_front", 0.36))
	_arm_x = float(dims.get("arm_x", 0.26))
	_hubs = PackedVector3Array([Vector3(-tf, _radius, -half), Vector3(tf, _radius, -half), Vector3(-tr, _radius, half), Vector3(tr, _radius, half)])
	var ax: Array = dims.get("steer_axis", [0.0, 0.309, 0.9511])
	_steer_axis = Vector3(ax[0], ax[1], ax[2]).normalized()


func _mat(path: String) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(path)
	return m


func _make_materials() -> void:
	_m_paint = _mat("res://formula/shaders/paint.gdshader")
	_m_paint.set_shader_parameter(&"digit_tex", load("res://buggy/tex_digits.png"))
	_m_paint.set_shader_parameter(&"decal_tex", load("res://formula/tex_decals.png"))
	_m_carbon = _mat("res://car/shaders/carbon.gdshader")
	_m_carbon.set_shader_parameter(&"tint", Vector3(0.038, 0.040, 0.044))
	_m_trim = _mat("res://car/shaders/trim.gdshader")
	_m_interior = _mat("res://car/shaders/trim.gdshader")
	_m_cockpit = _mat("res://car/shaders/cockpit.gdshader")
	_m_glass = _mat("res://car/shaders/glass.gdshader")
	_m_lights = _mat("res://car/shaders/lights.gdshader")
	_m_lights.set_shader_parameter(&"drl", 0.0)
	_m_lights.set_shader_parameter(&"tail", 0.35)
	_m_display = _mat("res://formula/shaders/display.gdshader")
	_m_wheel = _mat("res://formula/shaders/wheel.gdshader")
	_m_wheel.set_shader_parameter(&"decal_tex", load("res://formula/tex_decals.png"))
	_m_flare = _mat("res://car/shaders/flare.gdshader")
	_m_flare.set_shader_parameter(&"head", 0.85)
	_m_contact = _mat("res://car/shaders/contact.gdshader")
	_m_contact.set_shader_parameter(&"tex", load("res://formula/tex_contact.png"))
	_m_contact.render_priority = -1
	_m_dirty = [_m_paint, _m_carbon, _m_trim, _m_glass, _m_wheel]
	_m_grounded = [_m_paint, _m_carbon, _m_trim, _m_interior, _m_cockpit, _m_glass, _m_wheel]
	var mask: Texture2D = load("res://car/tex_dirt.res")
	var half: float = float(dims.get("wheelbase", 3.40)) * 0.5
	for m: ShaderMaterial in _m_dirty:
		m.set_shader_parameter(&"dirt_tex", mask)
		m.set_shader_parameter(&"dirt_axles", Vector2(-half, half))


func _apply_palette(accent: Color, helmet_col: Color) -> void:
	# Matches P in formula/src/make_formula.py (16 slots)
	var a: Color = accent.srgb_to_linear()
	var h: Color = helmet_col.srgb_to_linear()
	var pal: Array[Vector4] = [
		Vector4(0.022, 0.023, 0.025, 0.38), # 0 carbon
		Vector4(0.008, 0.008, 0.010, 0.14), # 1 gloss
		Vector4(0.26, 0.27, 0.29, 0.32),    # 2 titanium
		Vector4(0.006, 0.006, 0.007, 0.72), # 3 mesh/inlet
		Vector4(a.r, a.g, a.b, 0.42),       # 4 accent
		Vector4(0.018, 0.018, 0.020, 0.85), # 5 rubber
		Vector4(0.54, 0.55, 0.58, 0.26),    # 6 alu
		Vector4(0.84, 0.86, 0.88, 0.02),    # 7 mirror
		Vector4(a.r, a.g, a.b, 0.28),       # 8 caliper
		Vector4(0.024, 0.024, 0.026, 0.90), # 9 suede grips
		Vector4(0.32, 0.26, 0.22, 0.28),    # 10 inconel exhaust
		Vector4(0.016, 0.016, 0.018, 0.78), # 11 carbon bucket seat
		Vector4(0.030, 0.032, 0.038, 0.85), # 12 fireproof suit
		Vector4(h.r, h.g, h.b, 0.16),       # 13 glossy helmet
		Vector4(0.65, 0.04, 0.03, 0.35),    # 14 red rotary encoder
		Vector4(0.04, 0.26, 0.72, 0.35),    # 15 blue rotary encoder
	]
	var metal: PackedFloat32Array = [0.25, 0.0, 0.85, 0.0, 0.15, 0.0, 1.0, 1.0, 0.2, 0.0, 0.95, 0.0, 0.0, 0.35, 0.2, 0.2]
	for m: ShaderMaterial in [_m_trim, _m_interior]:
		m.set_shader_parameter(&"pal", pal)
		m.set_shader_parameter(&"pal_m", metal)
	var cpal: Array[Vector4] = pal.duplicate()
	cpal[0] = Vector4(0.075, 0.078, 0.084, 0.42)
	cpal[9] = Vector4(0.045, 0.045, 0.050, 0.92)
	cpal[11] = Vector4(0.050, 0.052, 0.056, 0.80)
	_m_cockpit.set_shader_parameter(&"pal", cpal)
	_m_cockpit.set_shader_parameter(&"pal_m", metal)


func _setup(m: GeometryInstance3D, n: String) -> void:
	m.name = n
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	mi.custom_aabb = AABB(Vector3(-1.25, -0.2, -2.4), Vector3(2.5, 1.4, 4.8))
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
	var caster: MeshInstance3D = _mesh_node("ShadowProxy")
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var sr: Node = (load("res://formula/formula_shadow.glb") as PackedScene).instantiate()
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
	_flares.custom_aabb = AABB(Vector3(-1.5, 0.0, -2.8), Vector3(3.0, 1.6, 5.6))
	add_child(_flames)
	_flames.setup(EXHAUSTS)
	_glow = OmniLight3D.new()
	_glow.name = "NightGlow"
	_glow.position = Vector3(0.6, 2.6, 4.2)
	_glow.omni_range = 7.0
	_glow.light_color = Color(1.0, 0.92, 0.82)
	_glow.light_energy = 3.8
	_glow.light_specular = 0.6
	_glow.visible = false
	add_child(_glow)
	_beam = SpotLight3D.new()
	_beam.name = "Beam"
	_beam.position = Vector3(0.0, 0.55, -2.15)
	_beam.rotation.x = deg_to_rad(-5.5)
	_beam.light_color = Color(0.92, 0.96, 1.0)
	_beam.light_energy = 44.0
	_beam.spot_range = 95.0
	_beam.spot_angle = 36.0
	_beam.spot_angle_attenuation = 0.75
	_beam.spot_attenuation = 0.8
	_beam.shadow_enabled = false
	_beam.visible = false
	add_child(_beam)
	var sp: Array = dims.get("steer_pivot", [0.0, 0.555, -0.28])
	_steering.position = Vector3(sp[0], sp[1], sp[2])


func _mesh_of(root: Node, n: String) -> Mesh:
	var m: MeshInstance3D = root.find_child(n) as MeshInstance3D
	return m.mesh if m != null else null


func _dress(target: MeshInstance3D, root: Node, n: String, cockpit: bool = false) -> void:
	var mesh: Mesh = _mesh_of(root, n)
	target.mesh = mesh
	if mesh == null:
		return
	for s: int in mesh.get_surface_count():
		var use: Material = null
		match mesh.surface_get_material(s).resource_name:
			"paint": use = _m_paint
			"carbon": use = _m_carbon
			"trim": use = _m_trim
			"glass": use = _m_glass
			"light": use = _m_lights
			"interior": use = _m_cockpit if cockpit else _m_interior
			"display": use = _m_display
		target.set_surface_override_material(s, use)


func _flare_mesh() -> ArrayMesh:
	var pts: Array[Vector3] = [Vector3(-0.178, 0.347, -2.10), Vector3(0.178, 0.347, -2.10), Vector3(0.0, 0.325, 2.37)]
	var corner: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var c: PackedColorArray = PackedColorArray()
	var u: PackedVector2Array = PackedVector2Array()
	for i: int in pts.size():
		for k: Vector2 in corner:
			v.append(pts[i])
			n.append(Vector3(0, 0, -1.0 if i < 2 else 1.0))
			c.append(Color(0.86, 0.94, 1.0) if i < 2 else Color(1.0, 0.04, 0.02))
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
