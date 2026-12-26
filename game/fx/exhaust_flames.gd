extends MeshInstance3D
## Nitro flames for any number of tail pipes, in one draw call, and none while they are out.
## Child of a vehicle's body: setup() with the pipe mouths in body space, then burn() once per frame.

const SHADER := preload("res://game/fx/exhaust_flames.gdshader")
## Low has no glow pass: its painted halo does all the work.
const HALO: Array[float] = [0.95, 0.30, 0.26]

var _mat := ShaderMaterial.new()
var _power := 0.0
var _flash := 0.0
var _was_on := false

func _init() -> void:
	name = "Flames"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat.shader = SHADER
	_mat.render_priority = 4
	material_override = _mat
	visible = false

## pipes: mouths in body space. They blow backwards (+Z), a touch upwards.
func setup(pipes: Array[Vector3]) -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var mid := Vector3.ZERO
	for i in pipes.size():
		mid += pipes[i] / pipes.size()
		for kind: float in [0.0, 0.5]:
			for k in 4:
				v.append(pipes[i])
				c.append(Color(float(i) / pipes.size(), kind, 0.0))
				uv.append(Vector2(k & 1, k >> 1))
	for k in 4:
		v.append(Vector3((k & 1) * 2.4 - 1.2, 0.03, mid.z - 0.3 + (k >> 1) * 2.2))
		c.append(Color(0.0, 1.0, 0.0))
		uv.append(Vector2(k & 1, k >> 1))
	for q in v.size() / 4:
		idx.append_array([q * 4, q * 4 + 1, q * 4 + 2, q * 4 + 2, q * 4 + 1, q * 4 + 3])
	n.resize(v.size())
	n.fill(Vector3(0.0, 0.05, 1.0).normalized())
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh = m
	custom_aabb = AABB(mid - Vector3(2.0, 1.0, 1.0), Vector3(4.0, 2.0, 3.5))

func set_quality(t: int) -> void:
	_mat.set_shader_parameter(&"halo", HALO[clampi(t, 0, 2)])

func burn(on: bool, dt: float) -> void:
	if on and not _was_on:
		_flash = 0.45
	_was_on = on
	if not on and _power <= 0.0:
		return
	_flash = maxf(0.0, _flash - dt * 1.6)
	_power = move_toward(_power, 1.0 if on else 0.0, dt * (14.0 if on else 7.0))
	visible = _power > 0.0
	_mat.set_shader_parameter(&"power", _power * (1.0 + _flash))

func put_out() -> void:
	_power = 0.0
	_was_on = false
	visible = false

## Behind the loading screen, so that the shader is ready before the first burn.
func prewarm(on: bool) -> void:
	visible = on
	_mat.set_shader_parameter(&"power", 0.5)
