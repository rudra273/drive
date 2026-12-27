class_name World
extends Node3D
## Drive Odyssey circuit: loads the baked payload in world/gen, instances it, and drives LOD / PVS / time of day.
signal built
signal progress(p: float)

const GEN := "res://world/gen/"
const TEX := "res://world/tex/"
const SH := "res://world/shaders/"
const HALF := 1536.0
const TIMES: PackedStringArray = ["Clear Day", "Golden Hour", "Dusk", "Overcast"]
## Suggested camera far plane; anything shorter clips the horizon.
const CAMERA_FAR := 12000.0
## Sun gain when real-time shadows are off (Low), matched against the other tiers.
const NO_SHADOW_SUN := 1.9
## Below this height nothing is drivable: treat as fallen out of the world.
const KILL_HEIGHT := -6.0

## Metres covered by the sharp first shadow range on High: the car and its shadow as seen by the chase camera.
const SHADOW_NEAR := 14.5

## Per tier: tree lod0 / lod1 ranges, grass range + density, shrub range + density, rock range, terrain lod distances.
## shadow: realtime distance for times 0-2, shorter when a low sun stretches each shadow pixel; baked shadows take over.
const TIER := [
	{"t0": 0.0, "t1": 26.0, "grass": 24.0, "gd": 0.35, "shrub": 30.0, "sd": 0.5, "rock": 0.0, "td": 0.8, "l1": 130.0, "l2": 135.0, "sup": 135.0, "shadow": [0.0, 0.0, 0.0], "wind": 0.0, "imp": 560.0, "road": 170.0, "props": 110.0, "cliff": 110.0},
	{"t0": 15.0, "t1": 44.0, "grass": 36.0, "gd": 0.7, "shrub": 80.0, "sd": 0.8, "rock": 70.0, "td": 0.9, "l1": 170.0, "l2": 300.0, "sup": 260.0, "shadow": [50.0, 42.0, 36.0], "wind": 1.0, "imp": 1500.0, "road": 260.0, "props": 260.0, "cliff": 240.0},
	{"t0": 16.0, "t1": 48.0, "grass": 50.0, "gd": 1.0, "shrub": 115.0, "sd": 1.0, "rock": 120.0, "td": 1.0, "l1": 220.0, "l2": 400.0, "sup": 380.0, "shadow": [65.0, 56.0, 50.0], "wind": 1.0, "imp": 3000.0, "road": 330.0, "props": 380.0, "cliff": 380.0},
]
## Sun energy, sky gain, ambient, exposure, fog density, aerial perspective, fog colour, glint
const TOD := [
	{"sun": Color(1.0, 0.965, 0.90), "e": 0.92, "gain": 0.92, "amb": 0.62, "exp": 1.0, "fog": 0.00010, "fogc": Color(0.66, 0.77, 0.90), "fe": 1.0, "dark": false, "glint": 1.0, "deep": Color(0.03, 0.21, 0.32), "lamps": 0.0, "scatter": 0.03},
	{"sun": Color(1.0, 0.82, 0.60), "e": 1.10, "gain": 0.80, "amb": 0.55, "exp": 1.0, "fog": 0.00016, "fogc": Color(0.84, 0.77, 0.68), "fe": 1.0, "dark": false, "glint": 1.0, "deep": Color(0.05, 0.19, 0.28), "lamps": 0.0, "scatter": 0.12},
	{"sun": Color(1.0, 0.62, 0.36), "e": 0.95, "gain": 0.34, "amb": 0.60, "exp": 1.0, "fog": 0.00020, "fogc": Color(0.72, 0.58, 0.52), "fe": 0.9, "dark": true, "glint": 1.2, "deep": Color(0.06, 0.14, 0.22), "lamps": 1.3, "scatter": 0.2},
	{"sun": Color(0.95, 0.97, 1.0), "e": 0.22, "gain": 0.55, "amb": 0.88, "exp": 1.0, "fog": 0.00034, "fogc": Color(0.70, 0.74, 0.78), "fe": 1.0, "dark": false, "glint": 0.4, "deep": Color(0.10, 0.23, 0.28), "lamps": 0.0, "scatter": 0.0},
]

## Haze per time of day. dust: density at sea level, layer height in metres, density at any height, height of the band in the sky in degrees.
## fill: [r, g, b, share] of the sky light replaced by a plain colour, which keeps the shade readable.
const AIR := [
	{"dust": [0.0004, 60.0, 0.00006, 4.0], "col": Vector3(0.66, 0.78, 0.90), "lit": Vector3(0.90, 0.94, 0.96), "halo": 0.0, "fill": [0.72, 0.82, 0.88, 0.32]},
	{"dust": [0.0010, 60.0, 0.00011, 7.0], "col": Vector3(0.72, 0.75, 0.80), "lit": Vector3(1.0, 0.84, 0.60), "halo": 0.7, "fill": [0.84, 0.80, 0.76, 0.48]},
	{"dust": [0.0011, 60.0, 0.00013, 7.0], "col": Vector3(0.56, 0.49, 0.58), "lit": Vector3(1.0, 0.61, 0.37), "halo": 0.7, "fill": [0.70, 0.60, 0.64, 0.52]},
	{"dust": [0.0014, 80.0, 0.00034, 7.0], "col": Vector3(0.70, 0.745, 0.785), "lit": Vector3(0.74, 0.78, 0.81), "halo": 0.0, "fill": [0.80, 0.84, 0.88, 0.0]},
]

var track_length := 0.0
var centerline := Curve3D.new()
var sun: DirectionalLight3D
var env: Environment
var is_built := false

var _p: PackedVector3Array
var _t: PackedVector3Array
var _hw: PackedFloat32Array
var _bank: PackedFloat32Array
var _ds := 2.0
var _n := 0
var _trk: Dictionary
var _tier := 1
var _tod := 0
var _mats: Dictionary = {}
var _lit: Array[ShaderMaterial] = []      # everything that samples the baked shadow map
var _cam_mats: Array[ShaderMaterial] = []  # everything that needs cam_pos
var _pvs: PackedByteArray
var _nc := 24
var _nsec := 0
var _sect := 32
var _leaf: Array[Dictionary] = []
var _super: Array[Dictionary] = []
var _seg: Array[Dictionary] = []
var _mid: Dictionary = {}   # merged distant meshes: 2 x 2 leaves, 2 x 2 supers, 4 road segments
var _big: Dictionary = {}
var _road_far: Dictionary = {}
var _cells: Array[Dictionary] = []
var _imps: Array[Dictionary] = []
var _ocean: MeshInstance3D
var _sky_mat: ShaderMaterial
var _last_sec := -99
var _last_pos := Vector3(1e9, 0, 0)
var _cam_s := -1.0
var _height: PackedFloat32Array
var _hn := 0
var _hcell := 8.0

# ---------------------------------------------------------------- interface

func time_names() -> PackedStringArray: return TIMES
func is_dark() -> bool: return TOD[_tod].dark

func spawn_transform() -> Transform3D:
	return respawn_transform(track_length - 14.0)

## Road-aligned transform at distance s, just above the surface, facing the driving direction (-Z forward).
func respawn_transform(s: float) -> Transform3D:
	var f := fposmod(s, track_length) / _ds
	var i := int(f) % _n
	var j := (i + 1) % _n
	var u := f - floorf(f)
	var fw := _t[i].lerp(_t[j], u).normalized()
	var r := Vector3(-fw.z, 0, fw.x).normalized()
	r = (r - Vector3.UP * lerpf(_bank[i], _bank[j], u)).normalized()
	var up := r.cross(fw).normalized()
	return Transform3D(Basis(r, up, -fw), _p[i].lerp(_p[j], u) + up * 0.05)

## {s: distance along lap, lateral: metres right of centre, width: road width}. Pass the previous s as hint: O(1).
func track_position(p: Vector3, hint: float = -1.0) -> Dictionary:
	var best := -1
	var bd := 1e18
	if hint >= 0.0:
		var c := int(hint / _ds)
		for k in range(-8, 13):
			var i := posmod(c + k, _n)
			var q := _p[i]
			var d := (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z)
			if d < bd: bd = d; best = i
		if bd > 900.0: best = -1
	if best < 0:
		best = _nearest(p)
	var a := _p[best]
	var t := _t[best]
	var l := sqrt(t.x * t.x + t.z * t.z)
	var tx := t.x / l
	var tz := t.z / l
	var dx := p.x - a.x
	var dz := p.z - a.z
	var along := dx * tx + dz * tz
	return {"s": fposmod(best * _ds + clampf(along, -_ds, _ds), track_length), "lateral": -dx * tz + dz * tx, "width": _hw[best] * 2.0}

func minimap_points() -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in range(0, _n, 6): o.append(Vector2(_p[i].x, _p[i].z))
	return o

func set_time_of_day(i: int) -> void:
	_tod = clampi(i, 0, 3)
	if is_built: _apply_tod()

func set_quality(tier: int) -> void:
	_tier = clampi(tier, 0, 2)
	if is_built: _apply_quality()

## Same as in OpenWorld: this world has no road to another one.
func exits() -> Array[Dictionary]: return []
func exit_by_id(_id: String) -> Dictionary: return {}
func exit_distance(_p: Vector3) -> float: return INF
func nearest_exit(_p: Vector3) -> int: return -1

## True when p is off the map, under the terrain or in the sea: the game should respawn at the last s.
func is_out_of_world(p: Vector3) -> bool:
	if in_tunnel(p): return false
	return p.y < 0.4 or p.y < terrain_height(p) - 6.0 or absf(p.x) > HALF - 40.0 or absf(p.z) > HALF - 40.0

## Coarse ground height (8 m grid, a little below the visible ground next to the road).
func terrain_height(p: Vector3) -> float:
	var fx := clampf((p.x + HALF) / _hcell, 0.0, _hn - 1.001)
	var fz := clampf((p.z + HALF) / _hcell, 0.0, _hn - 1.001)
	var i := int(fx); var j := int(fz)
	var u := fx - i; var v := fz - j
	return lerpf(lerpf(_height[j * _hn + i], _height[j * _hn + i + 1], u), lerpf(_height[(j + 1) * _hn + i], _height[(j + 1) * _hn + i + 1], u), v)

func in_tunnel(p: Vector3) -> bool:
	var a: Vector3 = _p[_trk.tu0]
	if p.x > a.x + 12.0 or p.x < _p[_trk.tu1].x - 12.0 or p.z > -500.0: return false
	var tp := track_position(p, _trk.tu0 * _ds + (a.x - p.x))
	var y := _p[int(tp.s / _ds) % _n].y
	return absf(tp.lateral) < 9.0 and p.y > y - 1.5 and p.y < y + 9.0

# ---------------------------------------------------------------- build

func build() -> void:
	if is_built: return
	_step(0.02)
	_trk = (load(GEN + "track.res") as WorldData).d
	_p = _trk.p; _t = _trk.t; _hw = _trk.hw; _bank = _trk.bank; _ds = _trk.ds; track_length = _trk.L; _n = _p.size()
	centerline.closed = false
	for i in range(0, _n, 3): centerline.add_point(_p[i], -_t[i] * _ds, _t[i] * _ds)
	centerline.add_point(_p[0], -_t[0] * _ds, _t[0] * _ds)
	_make_env()
	_make_materials()
	await _step(0.15)
	_build_collision((load(GEN + "collision.res") as WorldData).d)
	await _step(0.4)
	_build_terrain((load(GEN + "terrain.res") as WorldData).d)
	await _step(0.6)
	_build_road((load(GEN + "road.res") as WorldData).d)
	await _step(0.75)
	_build_veg((load(GEN + "veg.res") as WorldData).d)
	await _step(0.9)
	_build_ocean()
	is_built = true
	_apply_tod()
	_apply_quality()
	await _step(1.0)
	built.emit()

func _step(p: float) -> void:
	progress.emit(p)
	if is_inside_tree(): await get_tree().process_frame

func _mat(n: String, shader: String, tex := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH + shader + ".gdshader")
	for k: String in tex: m.set_shader_parameter(k, load(TEX + tex[k] + ".png"))
	_mats[n] = m
	return m

func _make_materials() -> void:
	var g := {"macro_tex": "macro", "control_tex": "control", "ground": "ground", "ground_n": "ground_n", "noise_tex": "noise"}
	_mat("terrain", "terrain_1", g)
	_mat("terrain_far", "terrain_far", {"macro_tex": "macro", "control_tex": "control", "noise_tex": "noise"})
	_mat("road", "road_1", {"asphalt": "asphalt", "asphalt_n": "asphalt_n", "noise_tex": "noise"}).set_shader_parameter("track_len", track_length)
	_mat("kerb", "kerb", {"noise_tex": "noise"})
	_mat("struct", "struct", {"ground": "ground", "noise_tex": "noise"})
	_mat("props", "props", {"atlas": "props"})
	_mat("tree0", "tree", {"atlas": "veg"})
	_mat("tree1", "tree", {"atlas": "veg"})
	_mat("tree_shadow", "tree", {"atlas": "veg"}).set_shader_parameter("lod_far", 1e6)
	_mat("imp", "impostor", {"atlas": "imp", "atlas_n": "imp_n"})
	_mat("grass", "ground_veg", {"atlas": "ground_veg", "macro_tex": "macro"})
	_mat("shrub", "ground_veg", {"atlas": "ground_veg", "macro_tex": "macro"}).set_shader_parameter("grass", 0.0)
	_mat("rock", "rock", {"albedo_tex": "rocks", "normal_tex": "rocks_n"}).set_shader_parameter("tint", Vector3(0.80, 0.76, 0.72))
	_mat("cliff", "rock", {"albedo_tex": "mountainside", "normal_tex": "mountainside_n"}).set_shader_parameter("range", 420.0)
	for k: String in _mats:
		_lit.append(_mats[k])
		_cam_mats.append(_mats[k])
	_mat("backdrop", "backdrop", {"noise_tex": "noise"})
	_mat("ocean", "ocean", {"waves": "waves", "sea_map": "sea", "noise_tex": "noise"})

func _inst(mesh: Mesh, mat: Material, pos := Vector3.ZERO, shadow := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(m)
	return m

func _mmi(mesh: Mesh, buf: PackedFloat32Array, mat: Material, shadow := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = buf.size() / 16
	mm.buffer = buf
	if mat == _mats.tree0 or mat == _mats.tree1: mm.set_meta("buf", buf)
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(m)
	return m

func _build_collision(d: Dictionary) -> void:
	# faces of the same surface are merged per soup; one static body per surface
	var bodies := {}
	for e: Dictionary in d.soups:
		var sf: int = e.surface
		if not bodies.has(sf): bodies[sf] = _body(sf)
		var sh := ConcavePolygonShape3D.new()
		sh.backface_collision = sf == 5
		sh.set_faces(e.f)
		var cs := CollisionShape3D.new()
		cs.shape = sh
		bodies[sf].add_child(cs)
	for b: int in bodies: add_child(bodies[b])
	# trunks near the road
	var tb := _body(5)
	tb.name = "Trunks"
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.32; cyl.height = 5.0
	for c: int in d.trunks:
		for q: Vector3 in d.trunks[c]:
			var owner_id := tb.create_shape_owner(tb)
			tb.shape_owner_add_shape(owner_id, cyl)
			tb.shape_owner_set_transform(owner_id, Transform3D(Basis.IDENTITY, q + Vector3(0, 2.4, 0)))
	add_child(tb)
	# coarse safety net under everything
	var hm := HeightMapShape3D.new()
	hm.map_width = d.safety_n; hm.map_depth = d.safety_n
	hm.map_data = d.safety
	var sb := _body(3)
	sb.name = "SafetyNet"
	var hs := CollisionShape3D.new()
	hs.shape = hm
	hs.scale = Vector3(d.safety_cell, 1.0, d.safety_cell)
	sb.add_child(hs)
	add_child(sb)

func _body(surface: int) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	b.set_meta("surface", surface)
	b.name = ["Asphalt", "Kerb", "Gravel", "Grass", "Sand", "Barrier"][surface]
	var pm := PhysicsMaterial.new()
	pm.friction = 0.25 if surface == 5 else 0.8
	b.physics_material_override = pm
	return b

func _build_terrain(d: Dictionary) -> void:
	_pvs = d.pvs; _nc = d.nc; _sect = d.section; _nsec = _pvs.size() / (_nc * _nc)
	_height = d.height; _hn = d.height_n; _hcell = d.height_cell
	for key: int in d.leaf:
		var e: Dictionary = d.leaf[key]
		var m := _inst(e.m[1], _mats.terrain, e.pos)
		m.visible = false
		_leaf.append({"n": m, "m": e.m, "c": (key / 64) * _nc + key % 64, "pos": e.pos, "s": (key / 64 / 4) * 64 + (key % 64) / 4, "mouth": e.has("mouth"), "lod": -1, "g": (key / 64 / 2) * 64 + (key % 64) / 2})
	for key: int in d["super"]:
		var e: Dictionary = d["super"][key]
		var m := _inst(e.m[0], _mats.terrain_far, e.pos)
		m.visible = false
		_super.append({"n": m, "pos": e.pos, "s": key, "g": (key / 64 / 2) * 64 + (key % 64) / 2})
	for k: int in d.mid: _mid[k] = _group(d.mid[k], _mats.terrain_far)
	for k: int in d.big: _big[k] = _group(d.big[k], _mats.terrain_far)
	var b := _inst(d.backdrop, _mats.backdrop)
	b.extra_cull_margin = 1000.0

func _group(e: Dictionary, mat: Material) -> Dictionary:
	var m := _inst(e.mesh, mat, e.pos)
	m.visible = false
	return {"n": m, "ok": true, "c": 0}

func _build_road(d: Dictionary) -> void:
	for k: int in d.far: _road_far[k] = _group(d.far[k], _mats.road)
	var segs := {}
	for e: Dictionary in d.meshes:
		if not segs.has(e.seg): segs[e.seg] = {"pos": e.pos, "lod": -1, "k": {}, "g": int(e.seg) / 4}
		var s: Dictionary = segs[e.seg]
		if not s.k.has(e.kind):
			var mat: Material = _mats[{"asphalt": "road", "verge": "terrain", "kerb": "kerb", "struct": "struct", "props": "props"}[e.kind]]
			s.k[e.kind] = {"n": _inst(e.mesh, mat, e.pos, e.kind in ["struct", "props"]), "m": {}}
		s.k[e.kind].m[e.lod] = e.mesh
	for i in segs.size(): _seg.append(segs[i])

func _build_veg(d: Dictionary) -> void:
	var ms: Dictionary = d.mesh
	for c in _nsec: _cells.append({"trees0": [], "trees1": [], "grass": [], "shrubs": [], "rocks": [], "cliffs": [], "casters": [], "pos": _p[mini(c * _sect + _sect / 2, _n - 1)]})
	for key: String in d.cells:
		var a := key.split("_")
		var c := a[1].to_int(); var sp := a[2].to_int()
		var buf: PackedFloat32Array = d.cells[key]
		var cell: Dictionary = _cells[c]
		match a[0]:
			"trees":
				cell.trees1.append(_mmi(ms["%s_1" % ["spruce", "pine", "broad"][sp]], buf, _mats.tree1))
			"near":
				cell.trees0.append(_mmi(ms["%s_0" % ["spruce", "pine", "broad"][sp]], buf, _mats.tree0))
				var ns := _mmi(ms["%s_1" % ["spruce", "pine", "broad"][sp]], buf, _mats.tree_shadow)
				ns.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				cell.casters.append(ns)
			"grass": cell.grass.append(_mmi(ms.grass_0, buf, _mats.grass))
			"shrubs": cell.shrubs.append(_mmi(ms.shrub_0, buf, _mats.shrub))
			"rocks": cell.rocks.append(_mmi(ms["rock%d_0" % sp], buf, _mats.rock))
			"cliffs": cell.cliffs.append(_mmi(ms.mountainside_0, buf, _mats.cliff))
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.center_offset = Vector3(0, 0.5, 0)
	for key: int in d.imp:
		var m := _mmi(q, d.imp[key], _mats.imp)
		var j := key / 64; var i := key % 64
		m.extra_cull_margin = 14.0
		_imps.append({"n": m, "j": j, "i": i, "pos": Vector3((i + 0.5) * 512.0 - HALF, 0, (j + 0.5) * 512.0 - HALF)})

func _build_ocean() -> void:
	var rings := 26; var seg := 56
	var v := PackedVector3Array([Vector3.ZERO]); var idx := PackedInt32Array(); var nn := PackedVector3Array([Vector3.UP])
	for r in rings:
		var rad := 12.0 * pow(11000.0 / 12.0, r / float(rings - 1))
		for s in seg:
			var a := TAU * s / seg
			v.append(Vector3(cos(a) * rad, 0, sin(a) * rad)); nn.append(Vector3.UP)
	for s in seg: idx.append_array([0, 1 + s, 1 + (s + 1) % seg])
	for r in rings - 1:
		for s in seg:
			var a := 1 + r * seg + s; var b := 1 + r * seg + (s + 1) % seg
			idx.append_array([a, a + seg, b + seg, a, b + seg, b])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = nn; arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_ocean = _inst(m, _mats.ocean)
	_ocean.extra_cull_margin = 2000.0

# ---------------------------------------------------------------- environment

func _make_env() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load(SH + "sky.gdshader")
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	add_child(sun)
	sun.light_angular_distance = 0.0
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_blend_splits = false

func _apply_tod() -> void:
	var c: Dictionary = TOD[_tod]
	var sd: Array = _trk.suns[_tod]
	var dir := Vector3(sd[0], sd[1], sd[2]).normalized()
	sun.basis = Basis.looking_at(-dir, Vector3.UP)
	sun.light_color = c.sun
	sun.light_energy = c.e
	sun.light_specular = 1.0
	var sk: Dictionary = _trk.sky[_tod]
	_sky_mat.set_shader_parameter("pano", load(GEN + "sky%d.res" % _tod))
	_sky_mat.set_shader_parameter("rot", deg_to_rad(sk.az) / TAU - atan2(dir.x, -dir.z) / TAU)
	_sky_mat.set_shader_parameter("sun_dir", dir)
	_sky_mat.set_shader_parameter("sun_col", Vector3(c.sun.r, c.sun.g, c.sun.b) * (0.0 if _tod == 3 else 1.0))
	_sky_mat.set_shader_parameter("gain", c.gain)
	var f: Color = c.fogc
	_sky_mat.set_shader_parameter("horizon", Vector3(f.r, f.g, f.b) * c.fe)
	env.ambient_light_energy = c.amb
	_apply_air(dir)
	env.tonemap_exposure = c.exp
	env.fog_light_color = f
	env.fog_light_energy = c.fe
	env.fog_density = c.fog
	env.fog_sun_scatter = c.scatter
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.0
	var sm: Texture2D = load(TEX + "shadow_%d.png" % _tod)
	for m in _lit: m.set_shader_parameter("shadow_map", sm)
	_mats.ocean.set_shader_parameter("deep", c.deep)
	_mats.ocean.set_shader_parameter("glint", c.glint)
	_mats.props.set_shader_parameter("lamps", c.lamps)
	_apply_shadow()

func _apply_air(dir: Vector3) -> void:
	var a: Dictionary = AIR[_tod]
	if a.fill[3] > 0.0:
		env.ambient_light_color = Color(a.fill[0], a.fill[1], a.fill[2])
		env.ambient_light_energy = 1.0
	env.ambient_light_sky_contribution = 1.0 - float(a.fill[3])
	_sky_mat.set_shader_parameter("haze", Vector2(1.0 / sin(deg_to_rad(a.dust[3])), a.halo))
	for m: ShaderMaterial in _lit + [_sky_mat, _mats.backdrop, _mats.ocean] as Array[ShaderMaterial]:
		m.set_shader_parameter("dust_layer", Vector4(a.dust[0], 1.0 / a.dust[1], 0.0, a.dust[2]))
		m.set_shader_parameter("dust_col", a.col); m.set_shader_parameter("dust_sun", a.lit); m.set_shader_parameter("to_sun", dir)

func _apply_shadow() -> void:
	var sd: float = 0.0 if _tod == 3 else TIER[_tier].shadow[_tod]
	sun.shadow_enabled = sd > 0.0
	# A shadowed sun is added in its own pass after tone mapping, which reads brighter than the single-pass sun Low uses.
	sun.light_energy = TOD[_tod].e * (NO_SHADOW_SUN if sd <= 0.0 and _tod != 3 else 1.0)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if _tier < 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = maxf(sd, 10.0)
	sun.directional_shadow_split_1 = SHADOW_NEAR / maxf(sd, SHADOW_NEAR * 2.0)
	sun.directional_shadow_fade_start = 0.75
	_last_pos = Vector3(1e9, 0, 0) # the range decides which casters are drawn
	for m in _lit: m.set_shader_parameter("rt_shadow", sd)
	_atlas(_tod == 2 and _tier == 2)

## At sunset the sun is 6 degrees high and stretches every texel of the 2048 shadow map into a tooth, so High gets a finer map then.
## The size is global and otherwise set by game/quality.gd, so it goes back to that value as soon as it is not needed, and when this world goes.
func _atlas(fine: bool) -> void:
	if fine: RenderingServer.directional_shadow_atlas_set_size(4096, true) # every time: quality.gd may just have set its own
	elif _fine_atlas: RenderingServer.directional_shadow_atlas_set_size(1024 if _tier == 0 else 2048, true)
	_fine_atlas = fine
var _fine_atlas := false

func _exit_tree() -> void: _atlas(false)

func _apply_quality() -> void:
	var q: Dictionary = TIER[_tier]
	_mats.terrain.shader = load(SH + "terrain_%d.gdshader" % _tier)
	_mats.road.shader = load(SH + "road_%d.gdshader" % _tier)
	_mats.tree0.set_shader_parameter("lod_far", q.t0)
	_mats.tree1.set_shader_parameter("lod_near", q.t0)
	_mats.tree1.set_shader_parameter("lod_far", q.t1)
	_mats.imp.set_shader_parameter("lod_near", q.t1)
	_mats.grass.set_shader_parameter("range", q.grass)
	_mats.shrub.set_shader_parameter("range", q.shrub)
	_mats.rock.set_shader_parameter("range", q.rock)
	for k: String in ["tree0", "tree1", "grass", "shrub"]: _mats[k].set_shader_parameter("wind", q.wind)
	for c in _cells:
		for m: MultiMeshInstance3D in c.trees0: _limit(m.multimesh, q.t0 + 2.0)
		for m: MultiMeshInstance3D in c.trees1: _limit(m.multimesh, q.t1 + 2.0)
		for m: MultiMeshInstance3D in c.grass: m.multimesh.visible_instance_count = int(m.multimesh.instance_count * q.gd)
		for m: MultiMeshInstance3D in c.shrubs: m.multimesh.visible_instance_count = int(m.multimesh.instance_count * q.sd)
	for m: Dictionary in _imps: m.n.multimesh.visible_instance_count = int(m.n.multimesh.instance_count * q.td)
	env.glow_enabled = _tier > 0
	env.glow_intensity = 0.35
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_apply_shadow()
	_last_sec = -99
	_last_pos = Vector3(1e9, 0, 0)

# ---------------------------------------------------------------- runtime culling

func _process(_dt: float) -> void:
	if not is_built: return
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var c := cam.global_position
	for m in _cam_mats: m.set_shader_parameter("cam_pos", c)
	_ocean.position = Vector3(snappedf(c.x, 4.0), 0.0, snappedf(c.z, 4.0))
	if c.distance_squared_to(_last_pos) > 36.0:
		_last_pos = c
		_update_visibility(c)

func _nearest(p: Vector3) -> int:
	var best := 0
	var bd := 1e18
	for i in range(0, _n, 6):
		var d := (_p[i].x - p.x) * (_p[i].x - p.x) + (_p[i].z - p.z) * (_p[i].z - p.z) + (_p[i].y - p.y) * (_p[i].y - p.y) * 0.25
		if d < bd: bd = d; best = i
	var b2 := best
	for k in range(-6, 7):
		var i := posmod(best + k, _n)
		var d := (_p[i].x - p.x) * (_p[i].x - p.x) + (_p[i].z - p.z) * (_p[i].z - p.z)
		if k == -6 or d < bd: bd = d; b2 = i
	return b2

## Trees are sorted by distance to the road (custom.b): draw only those the camera can get near to.
func _limit(mm: MultiMesh, road_dist: float) -> void:
	var b := mm.get_meta("buf") as PackedFloat32Array
	var k := 0
	while k * 16 < b.size() and b[k * 16 + 14] < road_dist: k += 1
	mm.visible_instance_count = k

func _update_visibility(c: Vector3) -> void:
	var q: Dictionary = TIER[_tier]
	var tp := track_position(c, _cam_s)
	_cam_s = tp.s
	var st := int(_cam_s / _ds) % _n
	# PVS is only valid near the road at driving heights
	var use_pvs := absf(tp.lateral) < 16.0 and c.y - _p[st].y < 5.5
	var base := (st / _sect) * _nc * _nc
	var sup_vis := {}
	var sup_near := {}
	var vis := PackedByteArray()
	vis.resize(_nc * _nc)
	for s in _super:
		var dx := maxf(absf(s.pos.x - c.x) - 256.0, 0.0); var dz := maxf(absf(s.pos.z - c.z) - 256.0, 0.0)
		sup_near[s.s] = dx * dx + dz * dz < q.sup * q.sup
	for k: int in _mid: _mid[k].ok = true; _mid[k].c = 0
	for k: int in _big: _big[k].ok = true; _big[k].c = 0
	for k: int in _road_far: _road_far[k].ok = true; _road_far[k].c = 0
	for l in _leaf:
		var v: bool = not use_pvs or _pvs[base + l.c] != 0
		if v:
			sup_vis[l.s] = true
			vis[l.c] = 1
		var n: MeshInstance3D = l.n
		if v and sup_near.get(l.s, true):
			var dx := maxf(absf(l.pos.x - c.x) - 64.0, 0.0); var dz := maxf(absf(l.pos.z - c.z) - 64.0, 0.0)
			var d := sqrt(dx * dx + dz * dz)
			var lod := 0 if (d < q.l1 * 0.5 or l.mouth) else (1 if d < q.l2 else 2)
			if not l.m.has(lod): lod = 1
			if _mid.has(l.g):
				if lod == 2: _mid[l.g].c += 1
				else: _mid[l.g].ok = false
			if lod != l.lod:
				l.lod = lod
				n.mesh = l.m[lod]
				n.material_override = _mats.terrain if lod < 2 else _mats.terrain_far
			n.visible = true
		else: n.visible = false
	for k: int in _mid: _mid[k].n.visible = _mid[k].ok and _mid[k].c > 1
	for l in _leaf:
		if l.n.visible and _mid.has(l.g) and _mid[l.g].n.visible: l.n.visible = false
	for s in _super:
		s.n.visible = not sup_near[s.s] and sup_vis.has(s.s)
		if _big.has(s.g):
			if sup_near[s.s]: _big[s.g].ok = false
			elif s.n.visible: _big[s.g].c += 1
	for k: int in _big: _big[k].n.visible = _big[k].ok and _big[k].c > 1
	for s in _super:
		if s.n.visible and _big.has(s.g) and _big[s.g].n.visible: s.n.visible = false
	for m in _imps:
		var d := Vector2(m.pos.x - c.x, m.pos.z - c.z).length() - 362.0
		var on := false
		if d < q.imp:
			for a in 4:
				for b in 4:
					if vis[(m.j * 4 + a) * _nc + m.i * 4 + b] != 0: on = true
		m.n.visible = on
	for i in _seg.size():
		var s: Dictionary = _seg[i]
		var cc := int((s.pos.z + HALF) / 128.0) * _nc + int((s.pos.x + HALF) / 128.0)
		var d := Vector2(s.pos.x - c.x, s.pos.z - c.z).length()
		var on := d < 230.0 or vis[cc] != 0
		var lod := 0 if d < q.road else 1
		for k: String in s.k:
			var e: Dictionary = s.k[k]
			e.n.visible = on and (k == "asphalt" or (k == "struct" and (d < q.props * 1.8 or s.pos.x > 960.0)) or (k == "verge" and d < q.props * 1.7) or d < q.props + 64.0)
			if s.lod != lod and e.m.has(lod): e.n.mesh = e.m[lod]
		s.lod = lod
		if on and _road_far.has(s.g):
			if lod == 1: _road_far[s.g].c += 1
			else: _road_far[s.g].ok = false
	for k: int in _road_far: _road_far[k].n.visible = _road_far[k].ok and _road_far[k].c > 1
	for s in _seg:
		if s.k.asphalt.n.visible and _road_far.has(s.g) and _road_far[s.g].n.visible: s.k.asphalt.n.visible = false
	for cell in _cells:
		var d := Vector2(cell.pos.x - c.x, cell.pos.z - c.z).length()
		_show(cell.trees0, d < q.t0 + 38.0 and q.t0 > 0.0)
		_show(cell.trees1, d < q.t1 + 40.0)
		_show(cell.casters, d < q.shadow[mini(_tod, 2)] + 40.0 and q.shadow[0] > 0.0)
		_show(cell.grass, d < q.grass + 36.0)
		_show(cell.shrubs, d < q.shrub + 40.0)
		_show(cell.rocks, q.rock > 0.0 and d < q.rock + 50.0)
		_show(cell.cliffs, d < q.cliff)

func _show(a: Array, on: bool) -> void:
	for n: Node3D in a:
		if n.visible != on: n.visible = on
