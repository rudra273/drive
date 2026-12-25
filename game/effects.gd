extends Node3D
## Tyre smoke, dust, sparks and skid marks. One draw call each, fixed pools, no allocation while driving.

const PUFF_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D puff : filter_linear_mipmap, repeat_disable;
uniform vec3 light = vec3(1.0);
varying flat vec4 tint;
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	float a = fract(float(INSTANCE_ID) * 0.6180) * 6.2831 + s * 0.5;
	mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	vec4 c = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	c.xy += r * VERTEX.xy * s;
	POSITION = PROJECTION_MATRIX * c;
	// Depth of a point nearer the eye: the flat puff then rarely slices through the car or road.
	vec4 n = PROJECTION_MATRIX * vec4(c.xyz * (1.0 - min(s * 0.6, 1.3) / max(-c.z, 2.0)), 1.0);
	POSITION.z = n.z / n.w * POSITION.w;
	tint = COLOR;
}
void fragment() {
	ALBEDO = tint.rgb * light;
	ALPHA = texture(puff, UV).r * tint.a;
}
"""
const SPARK_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
varying flat vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	float e = (1.0 - abs(UV.x * 2.0 - 1.0)) * UV.y;
	ALBEDO = tint.rgb * e * tint.a * 2.0;
}
"""
const SKID_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
void vertex() {
	// Pull towards the eye: stays on top of the road at any distance.
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * vec4(v.xyz * 0.9965, 1.0);
}
void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float groove = 0.80 + 0.20 * step(0.25, fract(UV.x * 4.0));
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * smoothstep(1.0, 0.72, x) * groove;
}
"""
const F := 16
const PUFFS := [36, 72, 120]
const SPARKS := [12, 28, 48]
const SKID_QUADS := [384, 768, 1280]
const ROUGH := [0.0, 0.9, 0.7, 0.5, 0.45, 0.0]

var car: RigidBody3D
## Loudest roughness under the wheels this tick, 0..1: shared with camera, audio and haptics.
var roughness := 0.0
var on_kerb := false

var _puff_n := 72
var _mm := MultiMesh.new()
var _buf := PackedFloat32Array()
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _size := PackedFloat32Array()
var _grow := PackedFloat32Array()
var _col := PackedColorArray()
var _next := 0
var _alive := 0
var _owed := PackedFloat32Array([0, 0, 0, 0])
var _puff_mat := ShaderMaterial.new()

var _spark_n := 28
var _smm := MultiMesh.new()
var _sbuf := PackedFloat32Array()
var _spos := PackedVector3Array()
var _svel := PackedVector3Array()
var _sage := PackedFloat32Array()
var _snext := 0
var _slive := 0

var _skid_n := 768
var _skid := ArrayMesh.new()
var _skid_i := 0
var _last := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var _last_half := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var _last_a := PackedFloat32Array([0, 0, 0, 0])
var _drawing := PackedByteArray([0, 0, 0, 0])
var _attr_stride := 0
var _vb := PackedByteArray()
var _ab := PackedByteArray()
var _skid_node := MeshInstance3D.new()

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_physics_priority = 50
	_puff_mat = _material(PUFF_SHADER, 2)
	_puff_mat.set_shader_parameter("puff", _puff_texture())
	_add_pool(_mm, _puff_mat)
	_add_pool(_smm, _material(SPARK_SHADER, 3))
	_skid_node.material_override = _material(SKID_SHADER, 1)
	_skid_node.mesh = _skid
	_skid_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_skid_node)
	set_tier(1)

func _material(code: String, priority: int) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = priority
	return m

func _add_pool(mm: MultiMesh, mat: Material) -> void:
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = QuadMesh.new()
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)
	add_child(n)

func setup(c: RigidBody3D) -> void:
	car = c
	car.connect("impact", _on_impact)

func set_dark(dark: bool) -> void:
	_puff_mat.set_shader_parameter("light", Vector3(0.20, 0.22, 0.27) if dark else Vector3(0.92, 0.92, 0.92))

func set_tier(t: int) -> void:
	_puff_n = PUFFS[t]
	_mm.instance_count = 0
	_mm.instance_count = _puff_n
	_buf.resize(_puff_n * F)
	_buf.fill(0.0)
	_pos.resize(_puff_n)
	_vel.resize(_puff_n)
	_col.resize(_puff_n)
	_age.resize(_puff_n)
	_life.resize(_puff_n)
	_size.resize(_puff_n)
	_grow.resize(_puff_n)
	_age.fill(1.0)
	_life.fill(1.0)
	_mm.buffer = _buf
	_mm.visible_instance_count = 0
	_next = 0
	_spark_n = SPARKS[t]
	_smm.instance_count = 0
	_smm.instance_count = _spark_n
	_sbuf.resize(_spark_n * F)
	_sbuf.fill(0.0)
	_spos.resize(_spark_n)
	_svel.resize(_spark_n)
	_sage.resize(_spark_n)
	_sage.fill(9.0)
	_smm.buffer = _sbuf
	_smm.visible_instance_count = 0
	_snext = 0
	_build_skids(SKID_QUADS[t])

func clear() -> void:
	_age.fill(1.0)
	_life.fill(1.0)
	_sage.fill(9.0)
	_build_skids(_skid_n)

## Puts one of everything in view so the shaders compile behind the loading screen.
func prewarm(at: Vector3) -> void:
	_puff(at, Vector3.ZERO, 0.4, 0.3, 0.0, Color(1, 1, 1, 0.01))
	_spark(at, Vector3.UP * 0.1)
	var r := Vector3.RIGHT * 0.1
	_quad(at - r, at + r, at - r + Vector3.BACK, at + r + Vector3.BACK, 0.01, 0.01, Color.BLACK)

func _physics_process(dt: float) -> void:
	if car == null:
		return
	var rough := 0.0
	on_kerb = false
	var speed: float = car.speed
	var body := car.global_transform
	var vel := car.linear_velocity
	for i in 4:
		var w: RefCounted = car.wheels[i]
		if not w.grounded:
			_drawing[i] = 0
			continue
		var surf: int = w.surface
		var slip: float = w.slip_intensity
		var at: Vector3 = w.contact
		var loose := surf >= 2 and surf <= 4
		if surf == 1:
			on_kerb = true
		rough = maxf(rough, ROUGH[surf])
		var rate := 0.0
		if loose:
			rate = clampf(speed * 1.1 + slip * 14.0, 0.0, 40.0) if speed > 3.0 or slip > 0.3 else 0.0
		elif slip > 0.6:
			rate = clampf((slip - 0.6) * 38.0, 0.0, 30.0)
		_owed[i] += rate * dt * _puff_n / 120.0
		if _owed[i] >= 1.0:
			_owed[i] = fmod(_owed[i], 1.0)
			var kick := vel * (0.62 if loose else 0.48) + Vector3(randf_range(-0.6, 0.6), randf_range(0.5, 1.2), randf_range(-0.6, 0.6))
			if loose:
				var c := Color("a3937c") if surf == 2 else Color("7f7a5c") if surf == 3 else Color("c5b28d")
				_puff(at + Vector3.UP * 0.15, kick, randf_range(0.7, 1.3), 0.5, 2.3, Color(c, clampf(speed / 32.0 + slip * 0.25, 0.2, 0.62)))
			else:
				_puff(at + Vector3.UP * 0.12, kick, randf_range(0.9, 1.7), 0.45, 2.5, Color(0.93, 0.94, 0.95, clampf((slip - 0.5) * 0.6, 0.05, 0.5)))
		_mark(i, w, at, loose, slip, body, speed)
	roughness = lerpf(roughness, rough * smoothstep(0.5, 6.0, speed), 0.2)

func _process(dt: float) -> void:
	_draw_puffs(dt)
	_draw_sparks(dt)

func _puff(p: Vector3, v: Vector3, life: float, size: float, grow: float, c: Color) -> void:
	var i := _next
	_next = (_next + 1) % _puff_n
	_pos[i] = p
	_vel[i] = v
	_age[i] = 0.0
	_life[i] = life
	_size[i] = size
	_grow[i] = grow
	_col[i] = c
	_alive = _puff_n

func _draw_puffs(dt: float) -> void:
	if _alive == 0:
		return
	var n := 0
	var drag := exp(-dt * 2.4)
	for i in _puff_n:
		if _age[i] >= _life[i]:
			continue
		_age[i] += dt
		var k := minf(_age[i] / _life[i], 1.0)
		var v := _vel[i] * drag
		v.y += dt * 0.35
		_vel[i] = v
		var p := _pos[i] + v * dt
		_pos[i] = p
		var s := _size[i] + _grow[i] * sqrt(k)
		var o := n * F
		var c := _col[i]
		_buf[o] = s
		_buf[o + 3] = p.x
		_buf[o + 5] = s
		_buf[o + 7] = p.y + s * 0.25
		_buf[o + 10] = s
		_buf[o + 11] = p.z
		_buf[o + 12] = c.r
		_buf[o + 13] = c.g
		_buf[o + 14] = c.b
		_buf[o + 15] = c.a * (1.0 - k) * minf(k * 18.0, 1.0)
		n += 1
	_alive = n
	_mm.visible_instance_count = n
	if n > 0:
		_mm.buffer = _buf

func _on_impact(strength: float, at: Vector3) -> void:
	if strength < 0.7:
		return
	var away := car.global_position - at
	away.y = 0.0
	away = away.normalized()
	for i in clampi(int(strength * 3.0), 3, _spark_n / 2):
		_spark(at, car.linear_velocity * randf_range(0.3, 0.8) + (away + Vector3(randf_range(-1, 1), randf_range(0.2, 1.4), randf_range(-1, 1))) * randf_range(1.0, 4.0))

func _spark(p: Vector3, v: Vector3) -> void:
	_spos[_snext] = p
	_svel[_snext] = v
	_sage[_snext] = randf_range(0.0, 0.15)
	_snext = (_snext + 1) % _spark_n
	_slive = 1

func _draw_sparks(dt: float) -> void:
	if _slive == 0:
		return
	var n := 0
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for i in _spark_n:
		if _sage[i] > 0.55:
			continue
		_sage[i] += dt
		var v := _svel[i] + Vector3.DOWN * 9.8 * dt
		_svel[i] = v
		var p := _spos[i] + v * dt
		_spos[i] = p
		var y := v * 0.03 + Vector3.UP * 0.01
		var x := y.cross(cam.global_position - p).normalized() * 0.018
		var o := n * F
		_sbuf[o] = x.x
		_sbuf[o + 1] = y.x
		_sbuf[o + 3] = p.x
		_sbuf[o + 4] = x.y
		_sbuf[o + 5] = y.y
		_sbuf[o + 7] = p.y
		_sbuf[o + 8] = x.z
		_sbuf[o + 9] = y.z
		_sbuf[o + 10] = 1.0
		_sbuf[o + 11] = p.z
		_sbuf[o + 12] = 1.0
		_sbuf[o + 13] = 0.72
		_sbuf[o + 14] = 0.32
		_sbuf[o + 15] = maxf(0.0, 1.0 - _sage[i] / 0.55)
		n += 1
	_slive = n
	_smm.visible_instance_count = n
	if n > 0:
		_smm.buffer = _sbuf

# --- skid marks: quads in one vertex buffer; only the 4 new vertices are uploaded ---------------------------

func _build_skids(n: int) -> void:
	_skid_n = n
	_skid_i = 0
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	v.resize(n * 4)
	var c := PackedColorArray()
	c.resize(n * 4)
	c.fill(Color(0, 0, 0, 0))
	var uv := PackedVector2Array()
	uv.resize(n * 4)
	var idx := PackedInt32Array()
	idx.resize(n * 6)
	for i in n:
		for k in 6:
			idx[i * 6 + k] = i * 4 + [0, 1, 2, 2, 1, 3][k]
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	_skid.clear_surfaces()
	_skid.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	_skid.custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)
	_attr_stride = RenderingServer.mesh_surface_get_format_attribute_stride(_skid.surface_get_format(0), n * 4)
	_vb.resize(48)
	_ab.resize(_attr_stride * 4)
	_drawing.fill(0)

func _mark(i: int, w: RefCounted, at: Vector3, loose: bool, slip: float, body: Transform3D, speed: float) -> void:
	var a := clampf((slip - 0.25) * 0.75, 0.0, 0.62) if not loose else clampf(speed * 0.05, 0.0, 0.34)
	if a <= 0.02 or speed < 0.6:
		_drawing[i] = 0
		return
	var half: Vector3 = body.basis.x.rotated(body.basis.y, -float(w.steer)) * 0.125
	var p: Vector3 = at + w.normal * 0.012
	if not _drawing[i]:
		_drawing[i] = 1
		_last[i] = p
		_last_half[i] = half
		_last_a[i] = 0.0
		return
	var gap: float = p.distance_to(_last[i])
	if gap < 0.32 + speed * 0.006:
		return
	if gap < 3.5:
		var c := Color(0.025, 0.025, 0.028) if not loose else Color(0.15, 0.12, 0.09)
		_quad(_last[i] - _last_half[i], _last[i] + _last_half[i], p - half, p + half, _last_a[i], a, c)
	_last[i] = p
	_last_half[i] = half
	_last_a[i] = a

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, a0: float, a1: float, col: Color) -> void:
	_vert(0, a, a0, col)
	_vert(1, b, a0, col)
	_vert(2, c, a1, col)
	_vert(3, d, a1, col)
	_skid.surface_update_vertex_region(0, _skid_i * 48, _vb)
	_skid.surface_update_attribute_region(0, _skid_i * _attr_stride * 4, _ab)
	_skid_i = (_skid_i + 1) % _skid_n

func _vert(k: int, p: Vector3, alpha: float, col: Color) -> void:
	_vb.encode_float(k * 12, p.x)
	_vb.encode_float(k * 12 + 4, p.y)
	_vb.encode_float(k * 12 + 8, p.z)
	var o := k * _attr_stride
	_ab.encode_u8(o, int(col.r * 255.0))
	_ab.encode_u8(o + 1, int(col.g * 255.0))
	_ab.encode_u8(o + 2, int(col.b * 255.0))
	_ab.encode_u8(o + 3, int(alpha * 255.0))
	_ab.encode_float(o + 4, float(k & 1))
	_ab.encode_float(o + 8, float(k >> 1))

func _puff_texture() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.frequency = 0.045
	n.fractal_octaves = 3
	n.seed = 4
	var img := Image.create(64, 64, false, Image.FORMAT_R8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 32.0
			var v := smoothstep(1.0, 0.15, d + n.get_noise_2d(x, y) * 0.38) * (0.72 + 0.5 * n.get_noise_2d(x * 1.7 + 90.0, y * 1.7))
			img.set_pixel(x, y, Color(clampf(v * smoothstep(1.0, 0.8, d), 0.0, 1.0), 0, 0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
