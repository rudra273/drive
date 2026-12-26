extends Node3D
## Tyre smoke, dust, sparks and skid marks. One draw call each, fixed pools, no allocation while driving.

const PUFF_SHADER := preload("res://game/fx/puff.gdshader")
const PUFF_SHEET := preload("res://game/fx/puffs.res")
const SandDrift := preload("res://game/fx/sand_drift.gd")
const Water := preload("res://game/water.gd")
const WaterFx := preload("res://game/water_fx.gd")
const BITS_SHADER := preload("res://game/fx/bits.gdshader")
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
## Floats per instance in the puff and bits buffers.
const PF := 20
const F := 16
const PUFFS := [36, 72, 120]
const SPARKS := [12, 28, 48]
const SKID_QUADS := [384, 768, 1280]
const ROUGH := [0.0, 0.9, 0.7, 0.5, 0.45, 0.0]
## Largest puff width as a share of its distance: caps how much of the screen one puff can fill.
const MAX_VIEW := [0.55, 0.7, 0.8]
## Few puffs on Low: start them wider so the trail has no gaps, and end them sooner to pay for it.
## Loose ground: dust hangs longer and spreads wider than tyre smoke, so its life and growth are stretched per tier.
const HANG: Array[float] = [1.5, 1.75, 2.0]
const SPREAD := 1.55
## Fine dust in the air is brighter than the ground it came from.
const AIRY := 1.28
## Share of the pool that steady dust may hold. More puffs than that would push out old ones in plain sight.
const POOL_SHARE := 0.92
const WIDER := [1.75, 1.2, 1.0]
const LASTS := [0.72, 0.9, 1.0]
const MIN_SHARE := 0.40
const GRAVITY := 9.8
## A light breeze off the sea. Smoke and dust end up drifting with it.
const WIND := Vector3(0.9, 0.0, 0.5)
## Per surface (smoke, kerb, gravel, grass, sand): colour, start width, growth, rise, life.
const DUST: Array[Color] = [Color(0.96, 0.97, 1.0), Color(0.96, 0.97, 1.0), Color(0.74, 0.67, 0.56), Color(0.66, 0.62, 0.46), Color(0.92, 0.82, 0.64)]
const START: Array[float] = [0.42, 0.42, 0.55, 0.40, 0.70]
const GROW: Array[float] = [2.5, 2.5, 2.7, 1.7, 3.2]
const RISE: Array[float] = [0.55, 0.55, 0.12, 0.10, 0.02]
const LIFE: Array[float] = [1.45, 1.45, 1.30, 0.95, 1.25]
## Wheels this close to the edge of the asphalt lift a thin trail above EDGE_SPEED (m/s).
const EDGE_WIDTH := 0.7
const EDGE_SPEED := 22.0

var car: RigidBody3D
## Loudest roughness under the wheels this tick, 0..1: shared with camera, audio and haptics.
var roughness := 0.0
var on_kerb := false
## Car's metres right of the road centre and half the road width, set by the game each tick. half 0 = unknown.
var road_lateral := 0.0
var road_half := 0.0

## Of the present vehicle: half the width of its skid marks, and the size of its smoke and dust.
var _tread := 0.125
var _bulk := 1.0

var _puff_n := 72
var _share := 0.6
var _wider := 1.2
var _lasts := 0.9
var _mm := MultiMesh.new()
var _buf := PackedFloat32Array()
var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _size := PackedFloat32Array()
var _grow := PackedFloat32Array()
var _col := PackedColorArray()
var _rise := PackedFloat32Array()
var _turn := PackedFloat32Array()
var _spin := PackedFloat32Array()
var _shape := PackedFloat32Array()
var _ground := PackedFloat32Array()
var _next := 0
var _alive := 0
var _owed := PackedFloat32Array()
var _loose_n := 0
var _hang := 1.75
var _drift := SandDrift.new()
## Set by the game: how deep each wheel stands in water.
var water: Water
var _splash := WaterFx.new()
var _plunges := 0
var _sandy := false
var _glow := 0.0
var _puff_mat := ShaderMaterial.new()

## Rough brightness of a lit surface, for the unlit stones and grass bits.
var _day := Color.WHITE
var _sun_col := Vector3.ZERO
var _sky_col := Vector3.ZERO
var _shade := 1.0

var _spark_n := 28
var _smm := MultiMesh.new()
var _sbuf := PackedFloat32Array()
var _spos := PackedVector3Array()
var _svel := PackedVector3Array()
var _sage := PackedFloat32Array()
var _slife := PackedFloat32Array()
var _scol := PackedColorArray()
var _sground := PackedFloat32Array()
## High: stones are bigger, sand throws them too, and they bounce once.
var _stones := false
var _snext := 0
var _slive := 0

var _skid_n := 768
var _skid := ArrayMesh.new()
var _skid_i := 0
var _last := PackedVector3Array()
var _last_half := PackedVector3Array()
var _last_a := PackedFloat32Array()
var _drawing := PackedByteArray()
var _attr_stride := 0
var _vb := PackedByteArray()
var _ab := PackedByteArray()
var _skid_node := MeshInstance3D.new()
## Marks made before the car was carried to another world. They move as a whole, and new ones start on a fresh strip.
var _old_skids := MeshInstance3D.new()
var _spare := ArrayMesh.new()
var _spare_n := 0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_physics_priority = 50
	_puff_mat = _material(PUFF_SHADER, 2)
	_puff_mat.set_shader_parameter("puff", PUFF_SHEET)
	_mm.use_custom_data = true
	_add_pool(_mm, _puff_mat, _octagon())
	_add_pool(_smm, _material(BITS_SHADER, 3), QuadMesh.new())
	var skid := Shader.new()
	skid.code = SKID_SHADER
	_skid_node.material_override = _material(skid, 1)
	_skid_node.mesh = _skid
	_skid_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_skid_node)
	_old_skids.material_override = _skid_node.material_override
	_old_skids.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_old_skids.visible = false
	add_child(_old_skids)
	add_child(_drift)
	add_child(_splash)
	set_tier(1)

func _material(sh: Shader, priority: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = priority
	return m

## The puff fits in a circle, so cutting the corners off its square saves 17% of the see-through pixels.
func _octagon() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in 8:
		var a := (i + 0.5) * TAU / 8.0
		var p := Vector2(cos(a), sin(a)) * 0.5 / cos(TAU / 16.0)
		v.append(Vector3(p.x, p.y, 0.0))
		uv.append(Vector2(p.x + 0.5, 0.5 - p.y))
		if i > 1:
			idx.append_array([0, i - 1, i])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func _add_pool(mm: MultiMesh, mat: Material, mesh: Mesh) -> void:
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)
	add_child(n)

## Called again for every vehicle that is chosen. cfg: "fx" of its entry in vehicle/registry.gd.
func setup(c: RigidBody3D, cfg: Dictionary) -> void:
	car = c
	_tread = cfg.tread
	_bulk = cfg.puff
	var n: int = car.wheels.size()
	_owed.resize(n)
	_last.resize(n)
	_last_half.resize(n)
	_last_a.resize(n)
	_drawing.resize(n)
	_owed.fill(0.0)
	_drawing.fill(0)
	_drift.setup(car, WIND)
	_splash.setup(n, _bulk)
	car.connect("impact", _on_impact)

## tod: the current entry of World.TOD. to_sun: unit vector towards the sun.
func set_light(tod: Dictionary, to_sun: Vector3) -> void:
	var sun: Color = tod.sun
	var haze: Color = tod.fogc
	# Softer than the sky picture's own gain: at dusk smoke still catches the bright horizon.
	var gain := pow(float(tod.gain), 0.4)
	var amb: float = tod.amb
	# Smoke scatters light many times over, so its shaded side is close to the grey of the whole sky.
	var sky := (Color(haze.v, haze.v, haze.v).lerp(haze, 0.45) * Color(0.95, 0.98, 1.06)) * (gain * lerpf(0.62, 1.0, clampf((amb - 0.62) / 0.26, 0.0, 1.0)))
	var direct := sun * (float(tod.e) * lerpf(0.16, 0.48, clampf(gain, 0.0, 1.0)))
	_sky_col = Vector3(sky.r, sky.g, sky.b)
	_sun_col = Vector3(direct.r, direct.g, direct.b)
	_day = sky + direct * 0.6
	_puff_mat.set_shader_parameter("sun_dir", to_sun)
	# Seen against a low sun, dust lights up from behind.
	_glow = 1.0 - smoothstep(0.10, 0.55, to_sun.y)
	_puff_mat.set_shader_parameter("back_glow", _glow)
	_light_drift(to_sun)
	_apply_light()

func _light_drift(to_sun: Vector3) -> void:
	var c := _dust[4] * _day
	_drift.set_light(Vector3(c.r, c.g, c.b) * AIRY, to_sun, _glow * 0.8)

## 1 in the open, 0 under a roof: smoke in the tunnel must not glow as if in the sun.
func set_open(k: float) -> void:
	if absf(k - _shade) > 0.01:
		_shade = k
		_apply_light()

func _apply_light() -> void:
	_puff_mat.set_shader_parameter("sun_col", _sun_col * _shade)
	_puff_mat.set_shader_parameter("sky_col", _sky_col * lerpf(0.5, 1.0, _shade))
	_splash.set_light(_day * lerpf(0.6, 1.0, _shade))

func set_tier(t: int) -> void:
	_puff_n = PUFFS[t]
	_share = maxf(_puff_n / 120.0, MIN_SHARE)
	_wider = WIDER[t]
	_lasts = LASTS[t]
	_hang = HANG[t]
	_stones = t == 2
	_puff_mat.set_shader_parameter("top", 1.0 if t == 0 else 1.5)
	_drift.set_tier(t)
	_splash.set_tier(t)
	_mm.instance_count = 0
	_mm.instance_count = _puff_n
	_buf.resize(_puff_n * PF)
	_buf.fill(0.0)
	_pos.resize(_puff_n)
	_vel.resize(_puff_n)
	_col.resize(_puff_n)
	_rise.resize(_puff_n)
	_turn.resize(_puff_n)
	_spin.resize(_puff_n)
	_shape.resize(_puff_n)
	_ground.resize(_puff_n)
	_puff_mat.set_shader_parameter("two_shapes", t > 0)
	_puff_mat.set_shader_parameter("max_view", MAX_VIEW[t])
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
	_slife.resize(_spark_n)
	_scol.resize(_spark_n)
	_sground.resize(_spark_n)
	_slife.fill(1.0)
	_sage.fill(9.0)
	_smm.buffer = _sbuf
	_smm.visible_instance_count = 0
	_snext = 0
	_build_skids(SKID_QUADS[t])

func clear() -> void:
	_age.fill(1.0)
	_life.fill(1.0)
	_sage.fill(9.0)
	_drift.clear()
	_splash.clear()
	_old_skids.visible = false
	_build_skids(_skid_n)

## Makes the strip that carry() needs, in some earlier frame.
func prepare_carry() -> void:
	if _spare_n != _skid_n:
		_spare_n = _skid_n
		_fill_skids(_spare, _skid_n)

## The car has been carried to another place without stopping: smoke, stones and skid marks go with it.
func carry(change: Transform3D) -> void:
	var turn := change.basis
	for i in _puff_n:
		if _age[i] < _life[i]:
			_ground[i] += (change * _pos[i]).y - _pos[i].y
			_pos[i] = change * _pos[i]
			_vel[i] = turn * _vel[i]
	for i in _spark_n:
		if _sage[i] <= _slife[i]:
			_sground[i] += (change * _spos[i]).y - _spos[i].y
			_spos[i] = change * _spos[i]
			_svel[i] = turn * _svel[i]
	_drift.clear()
	_splash.clear()
	prepare_carry()
	var full := _skid
	_skid = _spare
	_spare = full
	_spare_n = 0
	_skid_i = 0
	_skid_node.mesh = _skid
	_old_skids.mesh = full
	_old_skids.transform = change
	_old_skids.visible = true
	for i in _last.size():
		_last[i] = change * _last[i]
		_last_half[i] = turn * _last_half[i]

## For the dust of others (game/race_dust.gd): the same picture, shape, light and colours.
func puff_material() -> ShaderMaterial:
	return _puff_mat

func puff_mesh() -> Mesh:
	return _mm.mesh

func dust_color(surface: int) -> Color:
	return _dust[clampi(surface, 0, 4)] * Color(AIRY, AIRY, AIRY)

## The marks left on the other side of the line are out of sight for good.
func drop_old_skids() -> void:
	_old_skids.visible = false
	_old_skids.mesh = null

## Puts one of everything in view so the shaders compile behind the loading screen.
func prewarm(at: Vector3) -> void:
	_puff(at, Vector3.ZERO, 0.4, 0.3, 0.0, 0.0, at.y, Color(1, 1, 1, 0.2))
	_splash.prewarm(at)
	_bit(at, Vector3.UP * 0.1, 0.4, SPARK, at.y - 1.0)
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
	var loose_now := 0
	for i in _owed.size():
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
		if water != null and water.depth[i] > Water.WADE:
			var side := body.basis.x * signf((w.hub_local as Vector3).x)
			_drawing[i] = 0
			_splash.wheel(i, at, water.depth[i], vel, side if side != Vector3.ZERO else body.basis.x * (1.0 if randf() < 0.5 else -1.0), (w.hub_local as Vector3).z < 0.0, dt)
			continue
		var rate := 0.0
		var drift := 0.48
		var thin := false
		if loose:
			rate = clampf(speed * 1.1 + slip * 14.0, 0.0, 40.0) if speed > 3.0 or slip > 0.3 else 0.0
			drift = 0.62
			loose_now += 1
		elif slip > 0.6:
			rate = clampf((slip - 0.6) * 38.0, 0.0, 30.0)
		elif speed > EDGE_SPEED and road_half > 0.0:
			# Grit collects at the edge of the asphalt.
			var side: float = road_lateral + (w.hub_local as Vector3).x
			thin = absf(side) > road_half - EDGE_WIDTH
			rate = 18.0 if thin else 0.0
		rate *= _share
		if water != null:
			rate *= 1.0 - water.wet[i] # wet ground does not dust
		if loose:
			# Never faster than the pool can hold for a whole life; the last wheels throw most of it.
			var hold: float = LIFE[surf] * _lasts * _hang * maxi(_loose_n, 1)
			rate = minf(rate, _puff_n * POOL_SHARE / hold) * (1.6 if (w.hub_local as Vector3).z > 0.0 else 0.4)
		_owed[i] += rate * dt
		if _owed[i] >= 1.0:
			_owed[i] = fmod(_owed[i], 1.0)
			if thin:
				_edge_puff(at, vel * 0.45, speed)
			else:
				var out := body.basis.x * signf((w.hub_local as Vector3).x) * randf_range(0.0, 0.9 + speed * 0.05) if loose else Vector3.ZERO
				emit_wheel(at, vel * drift + out, slip, speed, surf, 0.45 if loose and (w.hub_local as Vector3).z < 0.0 else 1.0)
		_mark(i, w, at, loose, slip, body, speed)
	_loose_n = loose_now
	if water != null and water.share > 0.0:
		_wade(body, vel, speed, dt)
	if _drift.visible:
		_drift.step(car, dt, _shade)
	roughness = lerpf(roughness, rough * smoothstep(0.5, 6.0, speed), 0.2)

## The splash of driving in, once, and drops on the lens for the views from outside.
func _wade(body: Transform3D, vel: Vector3, speed: float, dt: float) -> void:
	if water.plunges != _plunges:
		_plunges = water.plunges
		for i in _owed.size():
			var w: RefCounted = car.wheels[i]
			if (w.hub_local as Vector3).z < 0.0 and water.depth[i] > Water.WADE:
				var side := body.basis.x * (signf((w.hub_local as Vector3).x) if _owed.size() > 2 else 1.0)
				var at: Vector3 = w.contact + Vector3.UP * water.depth[i]
				_splash.burst(at, vel, side, water.plunge)
				if _owed.size() == 2:
					_splash.burst(at, vel, -side, water.plunge)
	if speed > 7.0 and int(Settings.values["camera"]) != 3:
		_splash.splash_lens(water.share * clampf((speed - 7.0) / 14.0, 0.0, 1.0), dt)

func _process(dt: float) -> void:
	_draw_puffs(dt)
	_draw_sparks(dt)

## Colours of the loose ground in this world: "" (default), "snow" or "red" (desert).
func set_ground(kind: String) -> void:
	_dust = DUST.duplicate()
	_chip = STONE
	_blade = GRASS
	_rut = Color(0.15, 0.12, 0.09)
	match kind:
		"snow":
			_dust[2] = Color(0.90, 0.93, 0.98)
			_dust[3] = Color(0.95, 0.97, 1.0)
			_dust[4] = _dust[3]
			_chip = Color(0.86, 0.90, 0.96, 3.0)
			_blade = _chip
			_rut = Color(0.50, 0.55, 0.63)
		"red":
			_dust[2] = Color(0.78, 0.58, 0.42)
			_dust[3] = Color(0.80, 0.62, 0.45)
			_dust[4] = Color(0.86, 0.70, 0.52)
			_chip = Color(0.52, 0.36, 0.26, 3.0)
			_blade = _chip
	_drift.visible = kind == "red"

var _dust: Array[Color] = DUST.duplicate()
var _chip := STONE
var _blade := GRASS
var _rut := Color(0.15, 0.12, 0.09)

## One puff from a tyre, plus the odd stone or blade of grass. velocity: how fast the air behind the tyre is moving.
func emit_wheel(at: Vector3, velocity: Vector3, slip: float, speed: float, surface: int, strength: float = 1.0) -> void:
	var k := surface if surface >= 0 and surface <= 4 else 0
	var loose := k >= 2
	var v := velocity + Vector3(randf_range(-0.9, 0.9), randf_range(0.1, 0.9) if loose else randf_range(0.1, 1.3), randf_range(-0.9, 0.9))
	v += velocity * randf_range(-0.25, 0.25)
	var c := _dust[k]
	# Real dust is never one flat colour.
	var tone := randf_range(0.93, 1.04)
	c = Color(c.r * tone, c.g * tone, c.b * tone)
	if loose:
		c.a = clampf(speed / 27.0 + slip * 0.25, 0.22, 0.72) * (0.65 if k == 3 else 1.0)
		c *= Color(AIRY, AIRY, AIRY)
	else:
		c.a = clampf((slip - 0.45) * 0.62, 0.05, 0.62)
	c.a *= strength # lone puffs off the front wheels must not hide the car
	var hang := _hang if loose else 1.0
	_puff(at + Vector3.UP * 0.14, v, LIFE[k] * _lasts * hang * randf_range(0.75, 1.25), START[k] * _wider * randf_range(0.8, 1.3), GROW[k] * (SPREAD if loose else 1.0) * randf_range(0.7, 1.25), RISE[k], at.y, c)
	if _stones and (k == 2 or k == 4) and speed + slip * 6.0 > 9.0 and randf() < 0.5:
		_stone(at, velocity, speed, slip)
	if (k == 2 or k == 3) and speed + slip * 6.0 > 9.0 and randf() < 0.4:
		var up := clampf(speed * 0.09 + slip * 0.7, 0.8, 3.6)
		var fling := velocity * randf_range(0.7, 1.1) + Vector3(randf_range(-1.3, 1.3), randf_range(0.5, 1.0) * up, randf_range(-1.3, 1.3))
		_bit(at + Vector3.UP * 0.06, fling, randf_range(0.5, 0.8), _chip if k == 2 else _blade, at.y)

## A bigger stone off the tread: flies higher and bounces.
func _stone(at: Vector3, velocity: Vector3, speed: float, slip: float) -> void:
	var up := clampf(speed * 0.11 + slip * 0.9, 1.2, 4.2) * randf_range(0.5, 1.0)
	var fling := velocity * randf_range(0.5, 1.0) + Vector3(randf_range(-2.0, 2.0), up, randf_range(-2.0, 2.0))
	_bit(at + Vector3.UP * 0.08, fling, randf_range(0.8, 1.2), Color(_chip, 4.0), at.y)

## Thin trail from grit at the edge of the asphalt.
func _edge_puff(at: Vector3, v: Vector3, speed: float) -> void:
	_puff(at + Vector3.UP * 0.1, v + Vector3(randf_range(-0.4, 0.4), 0.3, randf_range(-0.4, 0.4)), randf_range(0.6, 0.9), 0.4, 1.8, 0.1, at.y,
		Color(_dust[2], 0.38 * smoothstep(EDGE_SPEED, EDGE_SPEED + 12.0, speed) + 0.06))

func _puff(p: Vector3, v: Vector3, life: float, size: float, grow: float, rise: float, ground: float, c: Color) -> void:
	var i := _next
	_next = (_next + 1) % _puff_n
	_pos[i] = p
	_vel[i] = v
	_age[i] = 0.0
	_life[i] = life
	_size[i] = size * _bulk
	_grow[i] = grow * _bulk
	_col[i] = c
	_rise[i] = rise
	_ground[i] = ground
	_turn[i] = randf() * TAU
	_spin[i] = randf_range(-0.7, 0.7)
	var a := randi() & 3
	_shape[i] = a + 4 * ((a + 1 + randi() % 3) & 3)
	_alive = _puff_n

func _draw_puffs(dt: float) -> void:
	if _alive == 0:
		return
	var n := 0
	var drag := exp(-dt * 2.2)
	# Slots are in order of birth. Draw from the far end of the trail to the near one, so puffs overlap correctly.
	var cam := get_viewport().get_camera_3d()
	var newest := posmod(_next - 1, _puff_n)
	var forward := cam == null or cam.global_position.distance_squared_to(_pos[newest]) < cam.global_position.distance_squared_to(_pos[_oldest()])
	for q in _puff_n:
		var i := (_next + q) % _puff_n if forward else posmod(newest - q, _puff_n)
		if _age[i] >= _life[i]:
			continue
		_age[i] += dt
		var k := minf(_age[i] / _life[i], 1.0)
		# Slows down to the speed of the breeze, not to a stop.
		var v := WIND + (_vel[i] - WIND) * drag
		v.y += dt * _rise[i] * 2.2
		_vel[i] = v
		var p := _pos[i] + v * dt
		_pos[i] = p
		_turn[i] += _spin[i] * dt
		# Bursts open, then swells slowly.
		var s := _size[i] + _grow[i] * (1.0 - (1.0 - k) * (1.0 - k)) * (0.75 + 0.25 * k)
		var o := n * PF
		var c := _col[i]
		var y := p.y + s * 0.17
		_buf[o] = s
		_buf[o + 3] = p.x
		_buf[o + 5] = s
		_buf[o + 7] = y
		_buf[o + 10] = s
		_buf[o + 11] = p.z
		_buf[o + 12] = c.r
		_buf[o + 13] = c.g
		_buf[o + 14] = c.b
		_buf[o + 15] = c.a * (1.0 - k) * minf(k * 16.0, 1.0) * (1.35 - 0.35 * k)
		_buf[o + 16] = _turn[i]
		_buf[o + 17] = _shape[i]
		_buf[o + 18] = k
		_buf[o + 19] = y - _ground[i]
		n += 1
	_alive = n
	_mm.visible_instance_count = n
	if n > 0:
		_mm.buffer = _buf

func _oldest() -> int:
	for q in _puff_n:
		var i := (_next + q) % _puff_n
		if _age[i] < _life[i]:
			return i
	return _next

func _on_impact(strength: float, at: Vector3) -> void:
	if strength < 0.7:
		return
	var away := car.global_position - at
	away.y = 0.0
	away = away.normalized()
	for i in clampi(int(strength * 3.0), 3, _spark_n / 2):
		_bit(at, car.linear_velocity * randf_range(0.3, 0.8) + (away + Vector3(randf_range(-1, 1), randf_range(0.2, 1.4), randf_range(-1, 1))) * randf_range(1.0, 4.0), randf_range(0.4, 0.55), SPARK, at.y - 5.0)

## Colour alpha 1 = glowing spark, 3 = solid bit, 4 = stone that bounces.
const SPARK := Color(1.0, 0.72, 0.32, 1.0)
const STONE := Color(0.50, 0.46, 0.40, 3.0)
const GRASS := Color(0.42, 0.47, 0.22, 3.0)

func _bit(p: Vector3, v: Vector3, life: float, c: Color, ground: float) -> void:
	_sground[_snext] = ground
	_spos[_snext] = p
	_svel[_snext] = v
	_sage[_snext] = 0.0
	_slife[_snext] = life
	if c.a > 1.5:
		var tone := randf_range(0.65, 1.1)
		c = Color(c.r * _day.r * tone, c.g * _day.g * tone, c.b * _day.b * tone, c.a)
	_scol[_snext] = c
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
		if _sage[i] > _slife[i]:
			continue
		_sage[i] += dt
		var v := _svel[i] + Vector3.DOWN * GRAVITY * dt
		_svel[i] = v
		var p := _spos[i] + v * dt
		var c := _scol[i]
		var solid := c.a > 1.5
		var big := c.a > 3.5
		if big and p.y < _sground[i] + 0.03 and v.y < 0.0:
			p.y = _sground[i] + 0.03
			_svel[i] = Vector3(v.x * 0.6, v.y * -0.35, v.z * 0.6)
		_spos[i] = p
		# Sparks are long streaks, stones barely longer than wide.
		var width := 0.018 if not solid else 0.010 + 0.006 * (i & 3) + (0.012 if big else 0.0)
		var y := v.normalized() * (width + v.length() * 0.003) if solid else v * 0.03 + Vector3.UP * 0.01
		var x := y.cross(cam.global_position - p).normalized() * width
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
		_sbuf[o + 12] = c.r
		_sbuf[o + 13] = c.g
		_sbuf[o + 14] = c.b
		var left := maxf(0.0, 1.0 - _sage[i] / _slife[i])
		_sbuf[o + 15] = 2.0 + minf(left * 5.0, 1.0) if solid else left
		n += 1
	_slive = n
	_smm.visible_instance_count = n
	if n > 0:
		_smm.buffer = _sbuf

# --- skid marks: quads in one vertex buffer; only the 4 new vertices are uploaded ---------------------------

func _build_skids(n: int) -> void:
	_skid_n = n
	_skid_i = 0
	_fill_skids(_skid, n)
	_attr_stride = RenderingServer.mesh_surface_get_format_attribute_stride(_skid.surface_get_format(0), n * 4)
	_vb.resize(48)
	_ab.resize(_attr_stride * 4)
	_drawing.fill(0)

func _fill_skids(into: ArrayMesh, n: int) -> void:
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
	into.clear_surfaces()
	into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	into.custom_aabb = AABB(Vector3.ONE * -10000.0, Vector3.ONE * 20000.0)

func _mark(i: int, w: RefCounted, at: Vector3, loose: bool, slip: float, body: Transform3D, speed: float) -> void:
	var a := clampf((slip - 0.25) * 0.75, 0.0, 0.62) if not loose else clampf(speed * 0.05, 0.0, 0.34)
	# Tyres that come out of the water leave a dark, wet track that fades out.
	var damp: float = water.wet[i] * 0.42 if water != null else 0.0
	var is_wet := damp > a
	a = maxf(a, damp)
	if a <= 0.02 or speed < 0.6:
		_drawing[i] = 0
		return
	var side: Vector3 = body.basis.x.rotated(body.basis.y, -float(w.steer))
	var half: Vector3 = (side - w.normal * side.dot(w.normal)).normalized() * _tread # flat on the ground, also under a leaning bike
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
		var c := Color(0.05, 0.05, 0.055) if is_wet else Color(0.025, 0.025, 0.028) if not loose else _rut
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
