extends Node3D
## Best-lap ghost: records the vehicle at 10 Hz and replays the stored lap as one cheap translucent mesh.

const RATE := 0.1
const FIELDS := 8
const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled;
uniform float fade = 1.0;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = mix(vec3(0.62, 0.86, 0.95), vec3(1.0), rim);
	ALPHA = (0.16 + 0.55 * rim) * fade;
}
"""

var playback := PackedFloat32Array()
var _rec := PackedFloat32Array()
var _next := 0.0
var _mesh: MeshInstance3D
var _mat: ShaderMaterial
## Closer than this to the player it is gone, m.
var _room := 4.0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mesh = MeshInstance3D.new()
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	visible = false

func begin() -> void:
	_rec = PackedFloat32Array()
	_next = 0.0

func record(t: float, xf: Transform3D) -> void:
	if t < _next or _rec.size() > 6000 * FIELDS:
		return
	_next = t + RATE
	var q := xf.basis.get_rotation_quaternion()
	for v: float in [t, xf.origin.x, xf.origin.y, xf.origin.z, q.x, q.y, q.z, q.w]:
		_rec.append(v)

func keep_recording() -> void:
	playback = _rec.duplicate()

func show_at(t: float, viewer: Vector3) -> void:
	var n := playback.size() / FIELDS
	if n < 2 or t > playback[(n - 1) * FIELDS]:
		visible = false
		return
	var i := clampi(int(t / RATE), 0, n - 2)
	while i > 0 and playback[i * FIELDS] > t:
		i -= 1
	while i < n - 2 and playback[(i + 1) * FIELDS] < t:
		i += 1
	var a := i * FIELDS
	var b := a + FIELDS
	var k := clampf((t - playback[a]) / maxf(playback[b] - playback[a], 0.001), 0.0, 1.0)
	var pos := Vector3(playback[a + 1], playback[a + 2], playback[a + 3]).lerp(Vector3(playback[b + 1], playback[b + 2], playback[b + 3]), k)
	var qa := Quaternion(playback[a + 4], playback[a + 5], playback[a + 6], playback[a + 7]).normalized()
	var qb := Quaternion(playback[b + 4], playback[b + 5], playback[b + 6], playback[b + 7]).normalized()
	global_transform = Transform3D(Basis(qa.slerp(qb, k)), pos)
	# Never hide the road: vanish when the ghost overlaps the player's own car.
	var near := clampf((pos.distance_to(viewer) - _room) / 6.0, 0.0, 1.0)
	_mat.set_shader_parameter("fade", near)
	visible = near > 0.01

## Shows this vehicle from now on. file: its low-detail model, parts: the meshes to merge, so the ghost is one draw call.
static var _hulls := {} ## by model file: joining the parts takes a while

func set_model(file: String, parts: Array, length: float) -> void:
	if not _hulls.has(file):
		_hulls[file] = _hull(file, parts)
	_mesh.mesh = _hulls[file]
	_room = maxf(4.0, length * 0.9)

func _hull(file: String, parts: Array) -> ArrayMesh:
	var root := (load(file) as PackedScene).instantiate()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	for part: String in parts:
		var node := root.find_child(part) as MeshInstance3D
		if node == null:
			continue
		for i in node.mesh.get_surface_count():
			var a := node.mesh.surface_get_arrays(i)
			var from := v.size()
			# A skinned mesh is taken as modelled, which is the riding pose.
			v.append_array(node.transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
			n.append_array(a[Mesh.ARRAY_NORMAL])
			for k: int in a[Mesh.ARRAY_INDEX]:
				idx.append(from + k)
	root.free()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
