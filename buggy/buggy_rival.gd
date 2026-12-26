class_name BuggyRival
extends Node3D
## A rival's buggy: one mesh, one draw for body, wheels and torn flag, plus one for the soft shadow under it. Meant for up to five at once.
## Origin on the ground, midway between the axles, front -Z. All rivals share mesh, textures and shader; colour and number are their own.
## Call pose() or update_from() once per rendered frame.

const MODEL: String = "res://buggy/buggy_rival.glb"
const COLORS: Array[Color] = [Color("a8261a"), Color("c48a14"), Color("23466f"), Color("d0cab8"), Color("4d5a2c")]
const SECOND: Array[Color] = [Color("d8c69a"), Color("1e1d1b"), Color("d0702a"), Color("8a2016"), Color("cfc09a")]
const FLAGS: Array[Color] = [Color("e0dccb"), Color("151515"), Color("e06a12"), Color("c40d0a"), Color("c9a227")]
const NUMBERS: Array[int] = [11, 5, 42, 64, 30]
const HUB: float = 0.46

static var _mesh: Mesh
static var _caster: Mesh

var _mat: ShaderMaterial = ShaderMaterial.new()
var _body: MeshInstance3D
var _contact: MeshInstance3D
var _wave: float = 0.0
var _wind: float = 0.14
var _blur: float = 0.0
var _dirt: float = 0.0


func _ready() -> void:
	if _mesh == null:
		var root: Node = (load(MODEL) as PackedScene).instantiate()
		_mesh = (root.find_child("Rival") as MeshInstance3D).mesh
		root.free()
		root = (load("res://buggy/buggy_shadow.glb") as PackedScene).instantiate()
		_caster = (root.find_child("ShadowProxy") as MeshInstance3D).mesh
		root.free()
	_mat.shader = load("res://buggy/shaders/rival.gdshader")
	_mat.set_shader_parameter(&"body_tex", load("res://buggy/tex_body.png"))
	_mat.set_shader_parameter(&"wear_tex", load("res://buggy/tex_wear.png"))
	_mat.set_shader_parameter(&"digit_tex", load("res://buggy/tex_digits.png"))
	_mat.set_shader_parameter(&"dirt_tex", load("res://car/tex_dirt.res"))
	_mat.set_shader_parameter(&"dirt_zone", Vector4(0.45, 1.20, 1.0, 2.1))
	_mat.set_shader_parameter(&"dirt_axles", Vector2(-1.40, 1.40))
	# rgb linear, roughness. Order matches P in buggy/src/make_buggy.py
	var none: Vector4 = Vector4(0.02, 0.02, 0.02, 0.6)
	var pal: Array[Vector4] = [
		Vector4(0.026, 0.026, 0.027, 0.62), Vector4(0.010, 0.010, 0.011, 0.28), Vector4(0.24, 0.235, 0.225, 0.48), Vector4(0.007, 0.007, 0.007, 0.75),
		Vector4(0.52, 0.51, 0.49, 0.24), none, none, Vector4(0.009, 0.009, 0.009, 0.95), Vector4(0.60, 0.57, 0.50, 0.4), none,
		Vector4(0.36, 0.36, 0.35, 0.42), Vector4(0.45, 0.05, 0.02, 0.45), Vector4(0.020, 0.021, 0.022, 0.5), Vector4(0.24, 0.17, 0.12, 0.45), none, Vector4(0.30, 0.25, 0.17, 0.9)]
	_mat.set_shader_parameter(&"pal", pal)
	_mat.set_shader_parameter(&"pal_m", PackedFloat32Array([0.0, 0.0, 0.8, 0.0, 1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.8, 0.0, 0.0, 0.7, 0.0, 0.0]))
	_body = _node("Body", _mesh)
	_body.material_override = _mat
	_body.custom_aabb = AABB(Vector3(-1.7, -0.3, -2.5), Vector3(3.0, 3.5, 5.7))
	var shade: MeshInstance3D = _node("ShadowProxy", _caster)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(3.4, 6.2)
	var cm: ShaderMaterial = ShaderMaterial.new()
	cm.shader = load("res://car/shaders/contact.gdshader")
	cm.set_shader_parameter(&"tex", load("res://buggy/tex_contact.png"))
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


## One of the five ready-made liveries: colour, stripes, flag, number and wear.
func set_look(i: int) -> void:
	i = posmod(i, COLORS.size())
	set_colors(COLORS[i], SECOND[i], FLAGS[i], NUMBERS[i], 0.45 + 0.13 * i)


func set_colors(paint: Color, stripes: Color, flag: Color, number: int, wear: float = 0.6) -> void:
	_mat.set_shader_parameter(&"base_color", paint)
	_mat.set_shader_parameter(&"second_color", stripes)
	_mat.set_shader_parameter(&"flag_color", flag)
	_mat.set_shader_parameter(&"number", float(clampi(number, 0, 99)))
	_mat.set_shader_parameter(&"wear", wear)


## Level 0 has no real shadows, so the caster can go; the soft one stays.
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


## Light coming back off the ground: hand on what the player's visual measured, or leave it.
func set_ground_light(light: Color) -> void:
	_mat.set_shader_parameter(&"ground_light", Vector3(light.r, light.g, light.b) * 0.17)


## speed m/s, steer rad (+ right), spin rad (+ rolling forward), hubs = height of each hub in body space (FL FR RL RR).
func pose(delta: float, speed: float, steer: float, spin: float, hubs: Vector4 = Vector4(HUB, HUB, HUB, HUB), on_ground: bool = true) -> void:
	_wind = lerpf(_wind, clampf(0.14 + absf(speed) / 38.0, 0.14, 1.0), 1.0 - exp(-delta * 2.5))
	_wave = fmod(_wave + delta * (2.4 + 20.0 * _wind), TAU * 1000.0)
	_blur = lerpf(_blur, smoothstep(6.0, 21.0, absf(speed)), 1.0 - exp(-delta * 9.0))
	_mat.set_shader_parameter(&"wind", _wind)
	_mat.set_shader_parameter(&"wave", _wave)
	_mat.set_shader_parameter(&"blur", _blur)
	_mat.set_shader_parameter(&"roll", Vector2(steer, fmod(spin, TAU)))
	_mat.set_shader_parameter(&"hub_y", hubs)
	_contact.visible = on_ground


## For a rival that runs on the full physics body.
func update_from(v: Vehicle, delta: float) -> void:
	var w: Array[WheelState] = v.wheels
	pose(delta, v.speed, v.steer_angle, w[0].spin, Vector4(w[0].hub_local.y, w[1].hub_local.y, w[2].hub_local.y, w[3].hub_local.y), w[0].grounded or w[3].grounded)
	set_brake(1.0 if v.brake > 0.03 else 0.0)
