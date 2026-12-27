extends Node3D
## Extension of OpenWorld for the city: joins kit buildings and street furniture into one mesh per map cell and material.
## Quadtree: 384 m cells (building LOD 2) > 128 m (LOD 1) > 64 m (LOD 0 or 1). Close cells are built on worker threads and dropped again.
const K := "res://worlds/kit_city/"
const HALF := 1536.0
const MATS := ["facade", "street", "cutout"]
## near: full detail, mid: LOD 1 instead of LOD 2, furn: street furniture, leaf: leaves and wire (metres to the cell)
const TIER := [
	{"near": 4.0, "mid": 14.0, "furn": 46.0, "leaf": 40.0},
	{"near": 75.0, "mid": 260.0, "furn": 260.0, "leaf": 200.0},
	{"near": 120.0, "mid": 380.0, "furn": 380.0, "leaf": 300.0},
]
const SIZE := [64.0, 128.0, 384.0, 768.0]
var w: OpenWorld
var _names: Array
var _src: Array = []       ## per piece: [lod][material] -> [vertices, normals, uv, uv2, colour, index] or null
var _col: Array = []       ## per piece: [[kind, pos, size or (radius, height)], ...]
var _bi: PackedInt32Array
var _bx: PackedFloat32Array
var _bs: PackedFloat32Array
var _fi: PackedInt32Array
var _fx: PackedFloat32Array
var _cells: Array[Dictionary] = [{}, {}, {}, {}]   ## level 0: 64 m, 1: 128 m, 2: 384 m, 3: 768 m (Low and Medium: four quiet 384 m cells in one draw). key -> cell
var _solid: Dictionary = {}
var _solid_at := Vector2i(-99, -99)
var _mats: Dictionary = {}
var _halo: MultiMeshInstance3D
var _halo_buf: PackedFloat32Array
var _tier := 1
var _pos := Vector3(1e9, 0, 0)
var _jobs: Dictionary = {}   ## task id -> [cell, lod, result]

func setup(world: OpenWorld, d: Dictionary) -> void:
	w = world
	var kit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(K + "kit.json"))
	for m: String in ["facade", "facade_low", "street", "cutout", "halo"]: _mats[m] = load(kit.materials[m])
	for m: String in ["facade", "facade_low", "street", "cutout"]: w._lit.append(_mats[m]) # haze
	_names = d.names
	for n: String in _names:
		var tint: Array = d.tint.get(n, [])      # parked cars: body shape and paint
		var e: Dictionary = kit.pieces[n] if kit.pieces.has(n) else d.extra[tint[0] if tint else n]
		var lods := []
		for l in mini(e.lods.size(), 3):
			var me: ArrayMesh = load(e.lods[l]) if e.lods[l] is String else e.lods[l]
			var by := [null, null, null]
			for s in me.get_surface_count():
				var a := me.surface_get_arrays(s)
				var u2: Variant = a[Mesh.ARRAY_TEX_UV2]
				if u2 == null: u2 = PackedVector2Array(); u2.resize(a[Mesh.ARRAY_VERTEX].size())
				if tint:
					var cl: PackedColorArray = a[Mesh.ARRAY_COLOR]
					for i in cl.size(): if u2[i].x > 7.5: cl[i] = Color(tint[1], tint[2], tint[3])
					a[Mesh.ARRAY_COLOR] = cl
				by[MATS.find(e.surfaces[s])] = [a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_TEX_UV], u2, a[Mesh.ARRAY_COLOR], a[Mesh.ARRAY_INDEX]]
			lods.append(by)
		_src.append(lods)
		var c := []
		for q: Dictionary in e.colliders: c.append([q.type, Vector3(q.pos[0], q.pos[1], q.pos[2]), Vector3(q.size[0], q.size[1], q.size[2]) if q.type == "box" else Vector2(q.radius, q.height)])
		_col.append(c)
	_bi = d.bi; _bx = d.bx; _bs = d.bs; _fi = d.fi; _fx = d.fx
	for lv in 4:
		var s: float = SIZE[lv]; var g: Dictionary = _cells[lv]
		for i in _bi.size(): _cell(g, lv, s, _bx[i * 6], _bx[i * 6 + 1], _bx[i * 6 + 2]).b.append(i)
		if lv < 2:
			for i in _fi.size(): _cell(g, lv, s, _fx[i * 4], _fx[i * 4 + 1], _fx[i * 4 + 2]).f.append(i)
		for k: int in g: g[k].y /= g[k].n
	# the two coarse levels are built once, on all cores
	var todo := []
	for lv: int in [1, 2, 3]: for k: int in _cells[lv]: todo.append([_cells[lv][k], lv, {}])
	var work := func(i: int) -> void: _merge(todo[i][0], todo[i][1], todo[i][2])
	var id := WorkerThreadPool.add_group_task(work, todo.size(), -1, true)
	while is_inside_tree() and not WorkerThreadPool.is_group_task_completed(id): await get_tree().process_frame
	WorkerThreadPool.wait_for_group_task_completion(id)
	for t: Array in todo: _commit(t[0], t[1], t[2])
	_make_halo(kit)

func _cell(g: Dictionary, lv: int, s: float, x: float, y: float, z: float) -> Dictionary:
	var i := int((x + HALF) / s); var j := int((z + HALF) / s); var k := j * 64 + i
	if not g.has(k): g[k] = {"lv": lv, "i": i, "j": j, "x": i * s - HALF, "z": j * s - HALF, "y": 0.0, "n": 0, "b": [], "f": [], "nodes": {}, "busy": {}, "lod": -1}
	var c: Dictionary = g[k]
	c.y += y; c.n += 1
	return c

## Joins everything in a cell. Runs on worker threads: only reads shared data. out: material -> surface arrays
func _merge(c: Dictionary, lod: int, out: Dictionary) -> void:
	var o := Vector3(c.x + SIZE[c.lv] * 0.5, c.y, c.z + SIZE[c.lv] * 0.5)
	for m in 3:
		var v := PackedVector3Array(); var nn := PackedVector3Array(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array()
		var cl := PackedColorArray(); var ix := PackedInt32Array(); var sd := PackedFloat32Array()
		for pass_ in 2:
			var building := pass_ == 0
			if building != (m == 0): continue
			for i: int in (c.b if building else c.f):
				var l: Array = _src[_bi[i] if building else _fi[i]]
				var a: Variant = l[mini(lod, l.size() - 1)][m]
				if a == null: continue
				var x := _bxf(i) if building else _fxf(i)
				x.origin -= o
				var base := v.size()
				v.append_array(x * (a[0] as PackedVector3Array))
				nn.append_array(Transform3D(x.basis.orthonormalized(), Vector3.ZERO) * (a[1] as PackedVector3Array))
				uv.append_array(a[2]); uv2.append_array(a[3]); cl.append_array(a[4])
				var src: PackedInt32Array = a[5]; var n := ix.size(); var cnt := src.size()
				ix.resize(n + cnt)
				for j in cnt: ix[n + j] = src[j] + base
				if building:
					var s := PackedFloat32Array(); s.resize(a[0].size()); s.fill(_bs[i]); sd.append_array(s)
		if v.is_empty(): continue
		var r := []; r.resize(Mesh.ARRAY_MAX)
		r[Mesh.ARRAY_VERTEX] = v; r[Mesh.ARRAY_NORMAL] = nn; r[Mesh.ARRAY_TEX_UV] = uv; r[Mesh.ARRAY_TEX_UV2] = uv2; r[Mesh.ARRAY_COLOR] = cl; r[Mesh.ARRAY_INDEX] = ix
		if m == 0: r[Mesh.ARRAY_CUSTOM0] = sd
		out[m] = r

func _commit(c: Dictionary, lod: int, res: Dictionary) -> void:
	var l := []
	for m: int in res:
		var me := ArrayMesh.new()
		me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, res[m], [], {}, (Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) if m == 0 else 0)
		var n := MeshInstance3D.new()
		n.mesh = me; n.material_override = _mat(m)
		n.position = Vector3(c.x + SIZE[c.lv] * 0.5, c.y, c.z + SIZE[c.lv] * 0.5)
		n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if c.lv == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visible = false
		add_child(n); l.append([m, n])
	c.nodes[lod] = l
	c.busy.erase(lod)

func _mat(m: int) -> Material: return _mats["facade_low" if m == 0 and _tier == 0 else MATS[m]]
func _bxf(i: int) -> Transform3D:
	var o := i * 6
	return Transform3D(Basis(Vector3.UP, _bx[o + 3]) * Basis.from_scale(Vector3(_bx[o + 4], 1.0, _bx[o + 5])), Vector3(_bx[o], _bx[o + 1], _bx[o + 2]))
func _fxf(i: int) -> Transform3D: return Transform3D(Basis(Vector3.UP, _fx[i * 4 + 3]), Vector3(_fx[i * 4], _fx[i * 4 + 1], _fx[i * 4 + 2]))

func _make_halo(kit: Dictionary) -> void:
	var at := PackedVector3Array(); var cl := PackedColorArray()
	for i in _fi.size():
		var e: Dictionary = kit.pieces.get(_names[_fi[i]], {})
		if e.get("lights") == null: continue
		var x := _fxf(i)
		for l: Dictionary in e.lights: at.append(x * Vector3(l.pos[0], l.pos[1], l.pos[2])); cl.append(Color(l.color[0], l.color[1], l.color[2]))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.mesh = load(kit.pieces.lamp_halo.lods[0]); mm.instance_count = at.size()
	for i in at.size(): mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, at[i])); mm.set_instance_color(i, cl[i])
	_halo = MultiMeshInstance3D.new()
	_halo.multimesh = mm; _halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _halo.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_halo)
	_halo_buf = mm.buffer
	_halo.custom_aabb = AABB(Vector3(-HALF, -100.0, -HALF), Vector3(HALF * 2.0, 600.0, HALF * 2.0))

## Lamp glows fade out at 420 m: the ones beyond are not drawn. The camera moves up to 8 m and trails the car between two calls.
func _near_halos() -> void:
	if _halo == null: return
	var mm := _halo.multimesh; var st := _halo_buf.size() / maxi(mm.instance_count, 1); var out := PackedFloat32Array(); var n := 0
	for o in range(0, _halo_buf.size(), st):
		var x := _halo_buf[o + 3] - _pos.x; var z := _halo_buf[o + 11] - _pos.z
		if x * x + z * z < 193600.0: out.append_array(_halo_buf.slice(o, o + st)); n += 1
	out.resize(_halo_buf.size())
	mm.buffer = out; mm.visible_instance_count = n

# ---------------------------------------------------------------- light and quality

func apply_tod(i: int) -> void:
	var t: Dictionary = w.TOD[i]
	var night := int(t.pano) < 0
	var f: Color = t.fogc
	var hor := Vector3(f.r, f.g, f.b)
	for m: String in _mats:
		var q: ShaderMaterial = _mats[m]
		q.set_shader_parameter("lamps", t.lamps)
		if m == "halo": continue
		q.set_shader_parameter("sky_top", Vector3(0.035, 0.042, 0.08) if night else Vector3(0.25, 0.46, 0.76).lerp(hor * 0.8, 0.0 if i == 0 else 0.5))
		q.set_shader_parameter("sky_hor", Vector3(0.20, 0.155, 0.165) if night else hor * 1.05)
		q.set_shader_parameter("night_amb", Vector3(0.108, 0.110, 0.150))
	_halo.visible = t.lamps > 0.0
	if night:
		w._sky_mat.set_shader_parameter("night_glow", Vector3(0.21, 0.155, 0.185))
		w._sky_mat.set_shader_parameter("night_zenith", Vector3(0.026, 0.032, 0.078))
	_shadow()

func _shadow() -> void: # moon shadows cannot be seen between the lamps
	if int(w.TOD[w._tod].pano) < 0: w.sun.shadow_enabled = false

func apply_quality(t: int) -> void:
	_tier = t
	for g in _cells: for k: int in g: for lod: int in g[k].nodes: for e: Array in g[k].nodes[lod]: e[1].material_override = _mat(e[0])
	_shadow()
	_pos = Vector3(1e9, 0, 0)

# ---------------------------------------------------------------- per frame

func _dist(c: Dictionary, p: Vector3) -> float:
	var s: float = SIZE[c.lv]
	var dx := maxf(maxf(c.x - p.x, p.x - c.x - s), 0.0); var dz := maxf(maxf(c.z - p.z, p.z - c.z - s), 0.0)
	return sqrt(dx * dx + dz * dz)

func _show(c: Dictionary, lod: int, d: float) -> void:
	var q: Dictionary = TIER[_tier]
	for l: int in c.nodes:
		for e: Array in c.nodes[l]:
			var on: bool = l == lod and (e[0] == 0 or d < (q.furn if e[0] == 1 else q.leaf))
			if e[1].visible != on: e[1].visible = on
			if on and c.lv == 0 and e[0] != 0: # small things cast shadows close by only
				var sh := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if d < 40.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if e[1].cast_shadow != sh: e[1].cast_shadow = sh

func update(p: Vector3, jump: bool) -> void:
	for id: int in _jobs.keys():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			var j: Array = _jobs[id]; _jobs.erase(id)
			_commit(j[0], j[1], j[2]); _pos.x = 1e9
			break
	if p.distance_squared_to(_pos) < 64.0: return
	_pos = p
	_near_halos()
	var q: Dictionary = TIER[_tier]
	var up := maxf(p.y - w.terrain_height(p) - 30.0, 0.0) # high above the city everything is far
	var whole := {}
	for kb: int in _cells[3]:
		var g: Dictionary = _cells[3][kb]
		whole[kb] = _tier < 2 and maxf(_dist(g, p), up) >= q.mid
		_show(g, 3 if whole[kb] else -1, 0.0)
	for ka: int in _cells[2]:
		var a: Dictionary = _cells[2][ka]
		var da := maxf(_dist(a, p), up); var split: bool = da < q.mid
		_show(a, -1 if split or whole[(a.j / 2) * 64 + a.i / 2] else 2, da)
		for bj in 3: for bi in 3:
			var b: Variant = _cells[1].get((a.j * 3 + bj) * 64 + a.i * 3 + bi)
			if b == null: continue
			var db := maxf(_dist(b, p), up); var ready: bool = split and db < q.near
			var kids: Array[Dictionary] = []
			for cj in 2: for ci in 2:
				var kid: Variant = _cells[0].get((b.j * 2 + cj) * 64 + b.i * 2 + ci)
				if kid != null: kids.append(kid)
			for c in kids:
				var dc := maxf(_dist(c, p), up); var lod := 0 if dc < q.near else 1
				if db < q.near + 50.0:
					if dc < q.near + 50.0: _need(c, 0, jump and db < q.near and lod == 0)
					if dc > q.near - 25.0: _need(c, 1, jump and db < q.near and lod == 1)
				elif db > q.near + 200.0: _drop(c)
				if not c.nodes.has(lod): lod = 1 - lod
				if not c.nodes.has(lod): ready = false
				c.lod = lod
			for c in kids: _show(c, c.lod if ready else -1, maxf(_dist(c, p), up))
			_show(b, 1 if split and not ready else -1, db)

func _need(c: Dictionary, lod: int, now: bool) -> void:
	if c.nodes.has(lod): return
	if now:
		if c.busy.has(lod): return # already on its way, the 128 m mesh stands in for it
		var r := {}; _merge(c, lod, r); _commit(c, lod, r); return
	if c.busy.has(lod): return
	c.busy[lod] = true
	var box := {}
	_jobs[WorkerThreadPool.add_task(_merge.bind(c, lod, box))] = [c, lod, box]

func _drop(c: Dictionary) -> void:
	if c.nodes.is_empty(): return
	for l: int in c.nodes: for e: Array in c.nodes[l]: e[1].queue_free()
	c.nodes.clear()

func _exit_tree() -> void:
	for id: int in _jobs: WorkerThreadPool.wait_for_task_completion(id)
	_jobs.clear()

## Solid boxes in the 3 x 3 cells around the car.
func focus_at(p: Vector3) -> void:
	var at := Vector2i(int((p.x + HALF) / 64.0), int((p.z + HALF) / 64.0))
	if at == _solid_at: return
	_solid_at = at
	for k: int in _solid.keys():
		if absi(k % 64 - at.x) > 2 or absi(k / 64 - at.y) > 2: _solid[k].free(); _solid.erase(k)
	for j in range(at.y - 1, at.y + 2):
		for i in range(at.x - 1, at.x + 2):
			var k := j * 64 + i
			if _solid.has(k) or not _cells[0].has(k): continue
			var b := w._body(5); var c: Dictionary = _cells[0][k]
			for n: int in c.b: _solids(b, _col[_bi[n]], _bxf(n), Vector2(_bx[n * 6 + 4], _bx[n * 6 + 5]))
			for n: int in c.f: _solids(b, _col[_fi[n]], _fxf(n), Vector2.ONE)
			add_child(b); _solid[k] = b

func _solids(b: StaticBody3D, l: Array, x: Transform3D, s: Vector2) -> void:
	for c: Array in l:
		var sh: Shape3D
		if c[0] == "box": sh = BoxShape3D.new(); sh.size = Vector3(c[2].x * s.x, c[2].y, c[2].z * s.y)
		else: sh = CylinderShape3D.new(); sh.radius = c[2].x; sh.height = c[2].y
		w._shape(b, sh, Transform3D(x.basis.orthonormalized(), x * (c[1] as Vector3)))
