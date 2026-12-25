extends Node3D
## Best-lap ghost: records the car at 10 Hz and replays the stored lap as one cheap translucent mesh.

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

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _hull()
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
	var near := clampf((pos.distance_to(viewer) - 4.0) / 6.0, 0.0, 1.0)
	_mat.set_shader_parameter("fade", near)
	visible = near > 0.01

## The low-detail body, its surfaces merged so the ghost is one draw call.
func _hull() -> ArrayMesh:
	var root := (load("res://car/car_low.glb") as PackedScene).instantiate()
	var src := (root.find_child("Body") as MeshInstance3D).mesh
	var st := SurfaceTool.new()
	for i in src.get_surface_count():
		st.append_from(src, i, Transform3D.IDENTITY)
	root.free()
	return st.commit()
