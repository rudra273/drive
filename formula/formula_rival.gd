class_name FormulaRival
extends Node3D
## Single-draw Formula GP rival for up to five Grand Prix opponents at once.
## Same public interface as BuggyRival (`set_look`, `set_quality`, `set_headlights`, `set_brake`,
## `set_dirt`, `set_dirt_color`, `set_ground_light`, `pose`, `update_from`).

const MODEL: String = "res://formula/formula_rival.glb"
const COLORS: Array[Color] = [Color("8b939b"), Color("e06208"), Color("111b3a"), Color("064b3b"), Color("0b4da8")]
const SECOND: Array[Color] = [Color("00b89c"), Color("191c22"), Color("e6b412"), Color("b8dc18"), Color("e84a8a")]
const BANDS: Array[Color] = [Color("e8b818"), Color("e01e1a"), Color("e01e1a"), Color("e8e6e0"), Color("e8b818")]
const NUMBERS: Array[int] = [44, 4, 1, 14, 10]
const HUB: float = 0.36

static var _mesh: Mesh
static var _caster: Mesh

var _mat: ShaderMaterial = ShaderMaterial.new()
var _body: MeshInstance3D
var _contact: MeshInstance3D
var _blur: float = 0.0
var _shown: float = 0.0
var _dirt: float = 0.0
var _clock: float = 0.0


func _ready() -> void:
	if _mesh == null:
		var root: Node = (load(MODEL) as PackedScene).instantiate()
		_mesh = (root.find_child("Rival") as MeshInstance3D).mesh
		root.free()
		root = (load("res://formula/formula_shadow.glb") as PackedScene).instantiate()
		_caster = (root.find_child("ShadowProxy") as MeshInstance3D).mesh
		root.free()
	_mat.shader = load("res://formula/shaders/rival.gdshader")
	_mat.set_shader_parameter(&"digit_tex", load("res://buggy/tex_digits.png"))
	_mat.set_shader_parameter(&"decal_tex", load("res://formula/tex_decals.png"))
	_mat.set_shader_parameter(&"dirt_tex", load("res://car/tex_dirt.res"))
	_mat.set_shader_parameter(&"dirt_axles", Vector2(-1.70, 1.70))
	_body = _node("Body", _mesh)
	_body.material_override = _mat
	_body.custom_aabb = AABB(Vector3(-1.3, -0.2, -2.8), Vector3(2.6, 1.8, 5.6))
	var shade: MeshInstance3D = _node("ShadowProxy", _caster)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(3.4, 6.2)
	var cm: ShaderMaterial = ShaderMaterial.new()
	cm.shader = load("res://car/shaders/contact.gdshader")
	cm.set_shader_parameter(&"tex", load("res://formula/tex_contact.png"))
	cm.render_priority = -1
	pm.material = cm
	_contact = _node("ContactShadow", pm)
	_contact.position.y = 0.012
	set_look(0)


func _node(n: String, mesh: Mesh) -> MeshInstance3D:
	var m: MeshInstance3D = MeshInstance3D.new()
	m.name = n
	m.mesh = mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m


func set_look(i: int) -> void:
	i = posmod(i, COLORS.size())
	_clock = i * 1.1
	_mat.set_shader_parameter(&"base_color", COLORS[i])
	_mat.set_shader_parameter(&"second_color", SECOND[i])
	_mat.set_shader_parameter(&"band_color", BANDS[i])
	_mat.set_shader_parameter(&"number", float(NUMBERS[i]))


func set_quality(t: int) -> void:
	($ShadowProxy as Node3D).visible = t > 0


func set_headlights(on: bool) -> void:
	_mat.set_shader_parameter(&"head", 1.0 if on else 0.0)


func set_brake(amount: float) -> void:
	_mat.set_shader_parameter(&"brake", amount)


func set_dirt(amount: float) -> void:
	if absf(amount - _dirt) >= 0.004:
		_dirt = amount
		_mat.set_shader_parameter(&"dirt", clampf(amount, 0.0, 1.0))


func set_dirt_color(c: Color) -> void:
	_mat.set_shader_parameter(&"dirt_col", c)


func set_ground_light(light: Color) -> void:
	_mat.set_shader_parameter(&"ground_light", Vector3(light.r, light.g, light.b) * 0.17)


func pose(delta: float, speed: float, steer: float, spin: float, hubs: Vector4 = Vector4(HUB, HUB, HUB, HUB), on_ground: bool = true) -> void:
	_clock = fmod(_clock + delta, TAU * 100.0)
	_blur = lerpf(_blur, smoothstep(8.0, 26.0, absf(speed)), 1.0 - exp(-delta * 9.0))
	_mat.set_shader_parameter(&"blur", _blur)
	_mat.set_shader_parameter(&"pulse", 0.5 + 0.5 * sin(_clock * 18.0))
	# as in FormulaVisual: faster than this it would seem to stand still. `spin` is only the pose of a standing car
	_shown = fmod(_shown + clampf(speed / HUB, -FormulaVisual.SHOWN_SPIN, FormulaVisual.SHOWN_SPIN) * delta, TAU)
	_mat.set_shader_parameter(&"roll", Vector2(steer, _shown if absf(speed) > 0.05 or _shown != 0.0 else fmod(spin, TAU)))
	_mat.set_shader_parameter(&"hub_y", hubs)
	_contact.visible = on_ground


func update_from(v: Vehicle, delta: float) -> void:
	var w: Array[WheelState] = v.wheels
	pose(delta, v.speed, v.steer_angle, w[0].spin, Vector4(w[0].hub_local.y, w[1].hub_local.y, w[2].hub_local.y, w[3].hub_local.y), w[0].grounded or w[3].grounded)
	set_brake(1.0 if v.brake > 0.03 else 0.0)
