extends MultiMeshInstance3D
## Dust behind the rivals: one draw with the player's own puff picture and light (game/effects.gd), and a small pool of its own, so that
## rivals never use up the player's trail.

const PF := 20
const POOL := [12, 24, 36]
const LIFE := 1.7
const WIND := Vector3(0.9, 0.0, 0.5)

var _n := 24
var _buf := PackedFloat32Array()
var _from := PackedVector3Array()
var _vel := PackedVector3Array()
var _age := PackedFloat32Array()
var _col := PackedColorArray()
var _next := 0
var _alive := false


func setup(effects: Node3D, tier: int) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)
	material_override = effects.puff_material()
	_n = POOL[tier]
	_from.resize(_n)
	_vel.resize(_n)
	_col.resize(_n)
	_age.resize(_n)
	_age.fill(9.0)
	_buf.resize(_n * PF)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = effects.puff_mesh()
	mm.instance_count = _n
	mm.visible_instance_count = 0
	multimesh = mm


func puff(at: Vector3, velocity: Vector3, c: Color) -> void:
	var i := _next
	_next = (_next + 1) % _n
	_from[i] = at
	_vel[i] = velocity
	_age[i] = 0.0
	_col[i] = c
	var o := i * PF
	_buf[o + 16] = randf() * TAU
	var a := randi() & 3
	_buf[o + 17] = a + 4 * ((a + 1 + randi() % 3) & 3)
	_alive = true


func _process(dt: float) -> void:
	if not _alive:
		return
	var n := 0
	for i in _n:
		var o := i * PF
		var age := _age[i]
		if age >= LIFE:
			_buf[o + 15] = 0.0 # the shader drops what cannot be seen
			continue
		age += dt
		_age[i] = age
		n += 1
		var k := minf(age / LIFE, 1.0)
		var size := 0.8 + 4.2 * k * (2.0 - k)
		# Slows down to the breeze: the way covered has a closed form, so nothing is summed up.
		var p := _from[i] + WIND * age + (_vel[i] - WIND) * ((1.0 - exp(-age * 2.2)) / 2.2)
		var c := _col[i]
		var y := p.y + size * 0.17
		_buf[o] = size
		_buf[o + 3] = p.x
		_buf[o + 5] = size
		_buf[o + 7] = y
		_buf[o + 10] = size
		_buf[o + 11] = p.z
		_buf[o + 12] = c.r
		_buf[o + 13] = c.g
		_buf[o + 14] = c.b
		_buf[o + 15] = c.a * (1.0 - k) * minf(k * 14.0, 1.0)
		_buf[o + 18] = k
		_buf[o + 19] = y - _from[i].y
	_alive = n > 0
	multimesh.visible_instance_count = _n if _alive else 0
	multimesh.buffer = _buf
