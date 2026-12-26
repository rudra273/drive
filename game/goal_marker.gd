extends MeshInstance3D
## Marks the next goal of a journey in the world: a low ring of light on the ground and a thin beam that is seen from far off. One draw.

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
varying float far;
void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	far = distance(CAMERA_POSITION_WORLD, at);
	// UV2.x: 1 = beam. It keeps a width on the screen and stands aside when the car is there.
	if (UV2.x > 0.5) VERTEX.xz *= clamp(far * 0.0035, 0.10, 2.2);
}
void fragment() {
	float up = 1.0 - UV.y;
	float a = UV2.x > 0.5 ? up * 0.60 * smoothstep(25.0, 70.0, far) : up * up * 0.75;
	ALBEDO = vec3(1.0, 0.76, 0.10);
	ALPHA = a * smoothstep(2200.0, 1500.0, far);
}
"""
const RING := 5.5
const SIDES := 32

func _init() -> void:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var kind := PackedVector2Array()
	var idx := PackedInt32Array()
	for part: Array in [[RING, 1.1, SIDES, 0.0], [1.0, 70.0, 8, 1.0]]:
		var o := v.size()
		var n: int = part[2]
		for i in n + 1:
			var a := TAU * i / n
			for k in 2:
				v.append(Vector3(cos(a) * float(part[0]), float(part[1]) * k, sin(a) * float(part[0])))
				uv.append(Vector2(float(i) / n, k))
				kind.append(Vector2(part[3], 0))
			if i < n:
				var q := o + i * 2
				idx.append_array([q, q + 1, q + 2, q + 2, q + 1, q + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = kind
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh = m
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.render_priority = 4
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	extra_cull_margin = 5.0
	hide()

func put(at: Vector3) -> void:
	global_position = at
	show()
