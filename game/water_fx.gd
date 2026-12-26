extends Node3D
## What water looks like when wheels run through it: spray (one draw), foam on the surface (one draw) and a few drops on the lens (one draw,
## not on Low). Fixed pools, no allocation while driving, nothing drawn once all has settled. A child of game/effects.gd, which calls
## wheel() for every wheel that is in water; how deep it is comes from game/water.gd.

const SPRAY := preload("res://game/fx/spray.gdshader")
const FOAM := preload("res://game/fx/foam.gdshader")
const SHEET := preload("res://game/fx/spray.res")
const F := 20
const SPRAY_N := [22, 44, 72]
const FOAM_N := [10, 20, 32]
const DROPS := 9
const DROP_LIFE := 1.3
const GRAVITY := 9.8
const DROP_SHADER := """
shader_type canvas_item;
render_mode unshaded;
varying flat vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float rim = smoothstep(0.55, 0.92, r);
	float spot = smoothstep(0.30, 0.05, length(q - vec2(-0.32, -0.38)));
	COLOR = vec4(tint.rgb * (0.55 + 0.45 * smoothstep(-0.7, 0.9, q.y) + spot), (0.10 + 0.30 * rim + 0.75 * spot) * smoothstep(1.0, 0.90, r) * tint.a);
}
"""

var _tier := 1
var _light := Color(0.8, 0.8, 0.8)
var _bulk := 1.0
var _owed := PackedFloat32Array()
var _way := PackedFloat32Array()

var _n := 44
var _mm := MultiMesh.new()
var _buf := PackedFloat32Array()
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _size := PackedFloat32Array()
var _dense := PackedFloat32Array()
var _level := PackedFloat32Array()
var _next := 0
var _alive := false

var _fn := 20
var _fmm := MultiMesh.new()
var _fbuf := PackedFloat32Array()
var _fage := PackedFloat32Array()
var _flife := PackedFloat32Array()
var _fsize := PackedFloat32Array()
var _fdense := PackedFloat32Array()
var _fnext := 0
var _falive := false

var _mats: Array[ShaderMaterial] = []
var _lens := CanvasLayer.new()
var _dmm := MultiMesh.new()
var _dage := PackedFloat32Array()
var _dat := PackedVector2Array()
var _dsize := PackedFloat32Array()
var _dnext := 0
var _dalive := false
var _downed := 0.0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_pool(_mm, SPRAY, 3, QuadMesh.new())
	_pool(_fmm, FOAM, 1, PlaneMesh.new())
	(_fmm.mesh as PlaneMesh).size = Vector2.ONE
	_lens.layer = 0 # over the picture, under the HUD
	_lens.hide()
	add_child(_lens)
	var sh := Shader.new()
	sh.code = DROP_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	_dmm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(1, -1) # y points down on a canvas
	_dmm.mesh = q
	_dmm.instance_count = DROPS
	_dage.resize(DROPS)
	_dage.fill(99.0)
	_dat.resize(DROPS)
	_dsize.resize(DROPS)
	var node := MultiMeshInstance2D.new()
	node.multimesh = _dmm
	node.material = m
	_lens.add_child(node)
	set_tier(_tier)

func _pool(mm: MultiMesh, sh: Shader, priority: int, mesh: Mesh) -> void:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = priority
	m.set_shader_parameter("sheet", SHEET)
	_mats.append(m)
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)
	add_child(n)

func setup(wheels: int, bulk: float) -> void:
	_bulk = bulk
	_owed.resize(wheels)
	_way.resize(wheels)
	_owed.fill(0.0)
	_way.fill(0.0)
	clear()

func set_tier(t: int) -> void:
	_tier = t
	_n = SPRAY_N[t]
	_fn = FOAM_N[t]
	_age.resize(_n)
	_life.resize(_n)
	_size.resize(_n)
	_dense.resize(_n)
	_level.resize(_n)
	_pos.resize(_n)
	_vel.resize(_n)
	_fage.resize(_fn)
	_flife.resize(_fn)
	_fsize.resize(_fn)
	_fdense.resize(_fn)
	_mm.instance_count = 0
	_mm.instance_count = _n
	_fmm.instance_count = 0
	_fmm.instance_count = _fn
	_buf.resize(_n * F)
	_fbuf.resize(_fn * F)
	_next = 0
	_fnext = 0
	clear()

func clear() -> void:
	_age.fill(1.0)
	_life.fill(1.0)
	_fage.fill(1.0)
	_flife.fill(1.0)
	_buf.fill(0.0)
	_fbuf.fill(0.0)
	_dage.fill(99.0)
	_mm.visible_instance_count = 0
	_fmm.visible_instance_count = 0
	_alive = false
	_falive = false
	_dalive = false
	_lens.hide()

## Brightness of a white thing in this light.
func set_light(c: Color) -> void:
	_light = Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0)) * Color(0.93, 0.97, 1.0)
	for m in _mats:
		m.set_shader_parameter("light", Vector3(_light.r, _light.g, _light.b))

## One of everything, for the loading screen.
func prewarm(at: Vector3) -> void:
	_spray(at, Vector3.UP, 0.4, 0.3, 0.2, at.y)
	_foam(at, 0.4, 0.4, 0.2)
	_drop()

## Once per tick for a wheel in water. outward: away from the vehicle, level.
func wheel(i: int, at: Vector3, depth: float, vel: Vector3, outward: Vector3, front: bool, dt: float) -> void:
	var speed := Vector2(vel.x, vel.z).length()
	if speed < 0.7:
		return
	var level := at.y + depth
	var deep := clampf(depth / 0.12, 0.35, 1.3)
	var top := Vector3(at.x, level, at.z)
	_way[i] += speed * dt
	var gap := 0.55 + speed * (0.05 if _tier == 2 else 0.09)
	if _way[i] > gap:
		_way[i] = fmod(_way[i], gap)
		_foam(top + outward * 0.15, randf_range(0.6, 0.8) * _bulk * (1.0 + speed * 0.02), randf_range(1.2, 1.7), clampf(0.25 + speed * 0.04, 0.0, 0.75))
	# The front wheels push the water aside; the rear ones run in their track.
	_owed[i] += minf(speed * (1.9 if front else 0.9), 34.0 if front else 16.0) * (_n / 72.0) * deep * dt
	while _owed[i] >= 1.0:
		_owed[i] -= 1.0
		var k := randf()
		var up := clampf(0.5 + speed * 0.20, 0.6, 4.6) * randf_range(0.55, 1.0) * deep
		var out := outward * (0.4 + speed * 0.17) * lerpf(0.5, 1.1, k)
		_spray(top + outward * 0.1 + vel * dt * k, vel * randf_range(0.25, 0.55) + out + Vector3.UP * up,
			(0.34 + minf(speed * 0.028, 0.65)) * _bulk * randf_range(0.75, 1.25), up * 2.0 / GRAVITY + 0.14, clampf(0.30 + speed * 0.05, 0.0, 0.88), level)

## Driving into the water: a burst on both sides.
func burst(at: Vector3, vel: Vector3, outward: Vector3, strength: float) -> void:
	for i in int(2.0 + strength * _n / 14.0):
		var up := lerpf(1.2, 5.2, strength) * randf_range(0.5, 1.0)
		_spray(at, vel * randf_range(0.35, 0.75) + outward * randf_range(0.5, 3.6) * (0.4 + strength) + Vector3.UP * up,
			lerpf(0.5, 1.15, strength) * _bulk * randf_range(0.8, 1.3), up * 2.0 / GRAVITY + 0.16, 0.85, at.y)

## Drops on the lens while there is spray in front of it. amount: 0..1.
func splash_lens(amount: float, dt: float) -> void:
	if _tier == 0:
		return
	_downed += amount * dt * 7.0
	if _downed >= 1.0:
		_downed = 0.0
		_drop()

func _spray(p: Vector3, v: Vector3, size: float, life: float, dense: float, level: float) -> void:
	var i := _next
	_next = (_next + 1) % _n
	_pos[i] = p
	_vel[i] = v
	_age[i] = 0.0
	_life[i] = life
	_size[i] = size
	_dense[i] = dense
	_level[i] = level
	var o := i * F
	_buf[o + 16] = randi() % 3
	_buf[o + 19] = 1.0 if randf() < 0.5 else -1.0
	_alive = true

func _foam(p: Vector3, size: float, life: float, dense: float) -> void:
	var i := _fnext
	_fnext = (_fnext + 1) % _fn
	_fage[i] = 0.0
	_flife[i] = life
	_fsize[i] = size
	_fdense[i] = dense
	var o := i * F
	_fbuf[o + 3] = p.x
	_fbuf[o + 5] = 1.0
	_fbuf[o + 7] = p.y + 0.015
	_fbuf[o + 11] = p.z
	_fbuf[o + 16] = randf() * TAU
	_falive = true

func _drop() -> void:
	var i := _dnext
	_dnext = (_dnext + 1) % DROPS
	var view := get_viewport().get_visible_rect().size
	_dat[i] = Vector2(randf_range(0.06, 0.94), randf_range(0.10, 0.80)) * view
	_dsize[i] = randf_range(12.0, 34.0) * view.y / 720.0
	_dage[i] = 0.0
	_dalive = true

func _process(dt: float) -> void:
	if _alive:
		_draw_spray(dt)
	if _falive:
		_draw_foam(dt)
	if _dalive:
		_draw_drops(dt)

func _draw_spray(dt: float) -> void:
	var any := false
	for i in _n:
		var o := i * F
		if _age[i] >= _life[i]:
			_buf[o + 15] = 0.0 # the shader drops what cannot be seen
			continue
		any = true
		_age[i] += dt
		var k := minf(_age[i] / _life[i], 1.0)
		var v := _vel[i] * exp(-dt * 0.7)
		v.y -= GRAVITY * dt
		_vel[i] = v
		var p := _pos[i] + v * dt
		_pos[i] = p
		_buf[o] = _size[i] * (0.65 + 1.25 * k)
		_buf[o + 1] = v.x
		_buf[o + 5] = v.y
		_buf[o + 9] = v.z
		_buf[o + 10] = 1.0
		_buf[o + 3] = p.x
		_buf[o + 7] = p.y
		_buf[o + 11] = p.z
		_buf[o + 15] = _dense[i] * minf(k * 14.0, 1.0) * (1.0 - k * k)
		_buf[o + 17] = k
		_buf[o + 18] = p.y - _level[i] + 0.05
	_alive = any
	_mm.visible_instance_count = _n if any else 0
	if any:
		_mm.buffer = _buf

func _draw_foam(dt: float) -> void:
	var any := false
	for i in _fn:
		var o := i * F
		if _fage[i] >= _flife[i]:
			_fbuf[o + 15] = 0.0
			continue
		any = true
		_fage[i] += dt
		var k := minf(_fage[i] / _flife[i], 1.0)
		var s := _fsize[i] * (1.0 + 2.6 * k * (2.0 - k))
		_fbuf[o] = s
		_fbuf[o + 10] = s
		_fbuf[o + 15] = _fdense[i] * (1.0 - k) * minf(k * 10.0, 1.0)
		_fbuf[o + 17] = k
	_falive = any
	_fmm.visible_instance_count = _fn if any else 0
	if any:
		_fmm.buffer = _fbuf

func _draw_drops(dt: float) -> void:
	var any := false
	for i in DROPS:
		_dage[i] += dt
		var k := _dage[i] / DROP_LIFE
		if k < 1.0:
			any = true
		var s := _dsize[i]
		_dmm.set_instance_transform_2d(i, Transform2D(Vector2(s, 0), Vector2(0, s * (1.0 + 0.25 * k)), _dat[i] + Vector2(0, s * 1.6 * k * k)))
		_dmm.set_instance_color(i, Color(_light, clampf((1.0 - k) * 2.0, 0.0, 1.0)))
	_dalive = any
	_lens.visible = any
