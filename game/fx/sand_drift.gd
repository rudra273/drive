extends MultiMeshInstance3D
## Sand blowing over the road ahead (desert). One draw call; a patch costs work only when it is placed.

const SHADER := preload("res://game/fx/sand_drift.gdshader")
const COUNT: Array[int] = [10, 20, 32]
const SPEED := 8.0
const SLOPE := 0.85

var _mat := ShaderMaterial.new()
var _n := 0
var _next := 0
var _now := 0.0
var _wait := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _along := Vector3.RIGHT

func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)
	_mat.shader = SHADER
	_mat.render_priority = 1
	_mat.set_shader_parameter(&"grain", load("res://car/tex_dirt.res"))
	_mat.set_shader_parameter(&"speed", SPEED)
	material_override = _mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	q.subdivide_width = 3
	multimesh.mesh = q
	visible = false

func setup(car: RigidBody3D, wind: Vector3) -> void:
	_ray.exclude = [car.get_rid()]
	_ray.collision_mask = 1
	_along = Vector3(wind.x, 0.0, wind.z).normalized()

func set_tier(t: int) -> void:
	_n = COUNT[t]
	multimesh.instance_count = 0
	multimesh.instance_count = _n
	clear()

func clear() -> void:
	for i in _n:
		multimesh.set_instance_custom_data(i, Color(-1000.0, 1.0, 0.0, 0.0))

func set_light(col: Vector3, to_sun: Vector3, glow: float) -> void:
	_mat.set_shader_parameter(&"col", col)
	_mat.set_shader_parameter(&"sun_dir", to_sun)
	_mat.set_shader_parameter(&"back_glow", glow)

## Once per physics tick, while visible. fade: 0 under a roof.
func step(car: RigidBody3D, dt: float, fade: float) -> void:
	if _now > 900.0: # small numbers keep the shader's clock exact
		_now = 0.0
		clear()
	_now += dt
	_mat.set_shader_parameter(&"now", _now)
	_wait -= dt
	if _wait > 0.0 or fade < 0.5:
		return
	var life := randf_range(1.5, 2.3)
	_wait = 1.9 / _n
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var look := -cam.global_basis.z
	look.y = 0.0
	look = look.normalized()
	# Closer together near the camera, where the gaps would show.
	var ahead := 9.0 + 55.0 * randf() * randf() + maxf(car.linear_velocity.dot(look), 0.0) * 0.9
	var p := cam.global_position + look * ahead + look.cross(Vector3.UP) * randf_range(-0.42, 0.42) * (ahead + 6.0) - _along * SPEED * life * 0.5
	_ray.from = Vector3(p.x, car.global_position.y + 5.0, p.z)
	_ray.to = _ray.from + Vector3.DOWN * 14.0
	var hit := car.get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty() or (hit.normal as Vector3).y < SLOPE:
		return
	var up: Vector3 = hit.normal
	var x := (_along - up * _along.dot(up)).normalized()
	var size := Vector2(randf_range(8.0, 14.0), randf_range(2.0, 4.0))
	multimesh.set_instance_transform(_next, Transform3D(Basis(x * size.x, up, x.cross(up) * size.y), (hit.position as Vector3) + up * 0.05))
	multimesh.set_instance_custom_data(_next, Color(_now, life, randf(), randf_range(0.55, 1.0)))
	_next = (_next + 1) % _n
