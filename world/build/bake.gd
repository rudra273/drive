extends SceneTree
## Converts world/build/raw/*.bin (from the Python generators) into compact resources in world/gen/.
## Run: tools/heavy.sh godot --headless -s res://world/build/bake.gd
const RAW := "res://world/build/raw/"
const GEN := "res://world/gen/"
const WD := preload("res://world/world_data.gd")
var f: FileAccess
var _arr := {} # mesh -> [arrays, position], input for the merged distant meshes

func _open(n: String) -> Array:
	f = FileAccess.open(RAW + n + ".bin", FileAccess.READ)
	return JSON.parse_string(FileAccess.get_file_as_string(RAW + n + ".json"))

func _b(e: Array) -> PackedByteArray:
	f.seek(int(e[0]))
	return f.get_buffer(int(e[1]))

func _mesh(e: Dictionary, compress := true, shade_uv2 := false) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _b(e.v).to_vector3_array()
	a[Mesh.ARRAY_INDEX] = _b(e.i).to_int32_array()
	if e.has("n"): a[Mesh.ARRAY_NORMAL] = _b(e.n).to_vector3_array()
	if e.has("uv"): a[Mesh.ARRAY_TEX_UV] = _b(e.uv).to_vector2_array()
	if e.has("uv2"): a[Mesh.ARRAY_TEX_UV2] = _b(e.uv2).to_vector2_array()
	if e.has("c"): a[Mesh.ARRAY_COLOR] = _b(e.c).to_color_array()
	if shade_uv2:   # MultiMesh without per-instance colour zeroes COLOR in the Compatibility renderer: carry shade/wind in UV2
		var cc: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var u2 := PackedVector2Array()
		for q in cc: u2.append(Vector2(q.r, q.g))
		a[Mesh.ARRAY_TEX_UV2] = u2
		a[Mesh.ARRAY_COLOR] = null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if compress else 0)
	_arr[m] = a
	return m

## One mesh out of several chunks (each {"mesh", "pos"}), so that a distant group costs one draw call.
func _merge(parts: Array, compress := true) -> Dictionary:
	var c := Vector3.ZERO
	for q: Dictionary in parts: c += q.pos / parts.size()
	var o := []
	o.resize(Mesh.ARRAY_MAX)
	var base := 0
	for q: Dictionary in parts:
		var a: Array = _arr[q.mesh]
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX].duplicate()
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX].duplicate()
		for i in v.size(): v[i] += q.pos - c
		for i in ix.size(): ix[i] += base
		base += v.size()
		for k in Mesh.ARRAY_MAX:
			if a[k] == null: continue
			var x: Variant = v if k == Mesh.ARRAY_VERTEX else (ix if k == Mesh.ARRAY_INDEX else a[k].duplicate())
			if o[k] == null: o[k] = x
			else: o[k].append_array(x)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, o, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if compress else 0)
	return {"mesh": m, "pos": c}

## 2 x 2 groups of a chunk grid at one LOD. Groups with a tunnel mouth stay separate.
func _merge_grid(g: Dictionary, lod: int) -> Dictionary:
	var parts := {}
	for key: int in g:
		var k := (key / 64 / 2) * 64 + (key % 64) / 2
		if not parts.has(k): parts[k] = []
		if g[key].has("mouth") or not g[key].m.has(lod): parts[k].append(null)
		else: parts[k].append({"mesh": g[key].m[lod], "pos": g[key].pos})
	var o := {}
	for k: int in parts:
		if parts[k].size() > 1 and not parts[k].has(null): o[k] = _merge(parts[k])
	return o

func _save(n: String, d: Dictionary) -> void:
	var r := WD.new()
	r.d = d
	var err := ResourceSaver.save(r, GEN + n + ".res", ResourceSaver.FLAG_COMPRESS)
	print("%s %s %.2f MB" % [n, error_string(err), FileAccess.get_file_as_bytes(GEN + n + ".res").size() / 1e6])

func _mm_buffer(rows: PackedFloat32Array, idx: PackedInt32Array, custom: Callable, tilt := 0.0) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(idx.size() * 16)
	var k := 0
	for i in idx:
		var j := i * 8
		var s := rows[j + 3]
		var b := Basis(Vector3.UP, rows[j + 4])
		if tilt > 0.0:
			b = Basis(Vector3(cos(rows[j + 6] * 40.0), 0, sin(rows[j + 6] * 40.0)), (rows[j + 6] - 0.5) * tilt) * b
		b = b.scaled(Vector3.ONE * s)
		var row := [b.x.x, b.y.x, b.z.x, rows[j], b.x.y, b.y.y, b.z.y, rows[j + 1], b.x.z, b.y.z, b.z.z, rows[j + 2]]
		for q in 12: o[k + q] = row[q]
		var c: Color = custom.call(j)
		o[k + 12] = c.r; o[k + 13] = c.g; o[k + 14] = c.b; o[k + 15] = c.a
		k += 16
	return o

func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var road := {"meshes": []}
	var col := {"soups": []}
	for e: Dictionary in _open("road"):
		if e.has("soup"):
			col.soups.append({"f": _b(e.soup).to_vector3_array(), "surface": int(e.surface)})
		else:
			var c: Array = e.center
			road.meshes.append({"mesh": _mesh(e, e.kind == "verge" or e.kind == "struct"), "pos": Vector3(c[0], c[1], c[2]), "kind": e.kind, "seg": int(e.seg), "lod": int(e.lod)})
	var far := {}
	for e: Dictionary in road.meshes:
		if e.kind == "asphalt" and e.lod == 1:
			if not far.has(e.seg / 4): far[e.seg / 4] = []
			far[e.seg / 4].append(e)
	road.far = {}
	for k: int in far: road.far[k] = _merge(far[k], false)
	_save("road", road)
	var ter := {"leaf": {}, "super": {}}
	for e: Dictionary in _open("terrain"):
		if e.has("soup"):
			col.soups.append({"f": _b(e.soup).to_vector3_array(), "surface": int(e.surface)})
		elif e.has("data"):
			if e.name == "pvs":
				ter.pvs = _b(e.data); ter.nc = int(e.nc); ter.section = int(e.section); ter.chunk = float(e.chunk)
			elif e.name == "safety":
				col.safety = _b(e.data).to_float32_array(); col.safety_n = int(e.shape[0]); col.safety_cell = float(e.cell)
			elif e.name == "height":
				ter.height = _b(e.data).to_float32_array(); ter.height_n = int(e.shape[0]); ter.height_cell = float(e.cell)
		elif e.kind == "backdrop":
			ter.backdrop = _mesh(e, false)
		else:
			var c: Array = e.center
			var g: Dictionary = ter.leaf if e.kind == "terrain" else ter["super"]
			var key := int(e.cj) * 64 + int(e.ci)
			if not g.has(key): g[key] = {"pos": Vector3(c[0], c[1], c[2]), "m": {}}
			g[key].m[int(e.get("lod", 0))] = _mesh(e)
			if e.has("mouth") and e.mouth: g[key].mouth = true
	ter.mid = _merge_grid(ter.leaf, 2); ter.big = _merge_grid(ter["super"], 0)
	print("merged: %d mid, %d big" % [ter.mid.size(), ter.big.size()])
	_save("terrain", ter)
	_scatter(col)
	_save("collision", col)
	# track
	f = FileAccess.open(RAW + "track.bin", FileAccess.READ)
	var tj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RAW + "track.json"))
	_save("track", {"p": _b(tj.p).to_vector3_array(), "t": _b(tj.t).to_vector3_array(), "hw": _b(tj.hw).to_float32_array(), "bank": _b(tj.bank).to_float32_array(), "ds": tj.ds, "L": tj.L, "br0": int(tj.br0), "br1": int(tj.br1), "tu0": int(tj.tu0), "tu1": int(tj.tu1), "suns": tj.suns, "sky": JSON.parse_string(FileAccess.get_file_as_string(RAW + "sky.json"))})
	for i in 4:
		var im := Image.create_from_data(2048, 576, false, Image.FORMAT_RGBE9995, FileAccess.get_file_as_bytes(RAW + "sky%d.bin" % i))
		ResourceSaver.save(ImageTexture.create_from_image(im), GEN + "sky%d.res" % i, ResourceSaver.FLAG_COMPRESS)
	print("bake done in %d ms" % (Time.get_ticks_msec() - t0))
	quit()

func _scatter(col: Dictionary) -> void:
	var veg := {"mesh": {}, "cells": {}, "imp": {}}
	for e: Dictionary in _open("veg"):
		if e.has("data"): veg.imp_size = _b(e.data).to_float32_array()
		else: veg.mesh[e.name] = _mesh(e, false, true)
	f = FileAccess.open(RAW + "scatter.bin", FileAccess.READ)
	var sj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RAW + "scatter.json"))
	for kind: String in ["trees", "shrubs", "rocks", "grass", "cliffs"]:
		var r: PackedFloat32Array = _b(sj[kind].a).to_float32_array()
		var cell: PackedInt32Array = _b(sj[kind].cell).to_int32_array()
		var groups := {}
		var impg := {}
		for i in cell.size():
			var sp := int(r[i * 8 + 5])
			if kind == "trees":
				var ik := int((r[i * 8 + 2] + 1536.0) / 512.0) * 64 + int((r[i * 8] + 1536.0) / 512.0)
				if not impg.has(ik): impg[ik] = PackedInt32Array()
				impg[ik].append(i)
			if cell[i] < 0: continue
			var k := cell[i] * 8 + (sp if kind in ["trees", "rocks", "cliffs"] else 0)
			if not groups.has(k): groups[k] = PackedInt32Array()
			groups[k].append(i)
		if kind == "trees":   # nearest to the road first: tiers cut the tail of each list
			for g: Dictionary in [groups, impg]:
				for k: int in g:
					var l: Array = Array(g[k])
					l.sort_custom(func(x: int, y: int) -> bool: return r[x * 8 + 7] < r[y * 8 + 7])
					g[k] = PackedInt32Array(l)
		for k: int in groups:
			var buf: PackedFloat32Array
			match kind:
				"grass": buf = _mm_buffer(r, groups[k], func(j: int) -> Color: return Color(r[j + 5], r[j + 6], 0, 0))
				"shrubs": buf = _mm_buffer(r, groups[k], func(j: int) -> Color: return Color(r[j + 5] * 0.25, r[j + 6], 0, 0))
				"rocks": buf = _mm_buffer(r, groups[k], func(j: int) -> Color: return Color(0, r[j + 6], 0, 0), 0.7)
				_: buf = _mm_buffer(r, groups[k], func(j: int) -> Color: return Color(r[j + 5], r[j + 6], r[j + 7], 0))
			veg.cells["%s_%d_%d" % [kind, k / 8, k % 8]] = buf
			if kind == "trees":   # only trees this close to the road ever need the detailed mesh
				var nearby := PackedInt32Array()
				for i: int in groups[k]:
					if r[i * 8 + 7] < 32.0: nearby.append(i)
				if not nearby.is_empty(): veg.cells["near_%d_%d" % [k / 8, k % 8]] = _mm_buffer(r, nearby, func(j: int) -> Color: return Color(r[j + 5], r[j + 6], r[j + 7], 0))
		for k: int in impg:
			veg.imp[k] = _mm_buffer(r, impg[k], func(j: int) -> Color: return Color(r[j + 5], r[j + 6], r[j + 7] if cell[int(j / 8.0)] >= 0 else 9999.0, 0))
		if kind == "trees":   # trunk colliders near the road
			var tr := {}
			for i in cell.size():
				if cell[i] >= 0 and r[i * 8 + 7] < 32.0:
					if not tr.has(cell[i]): tr[cell[i]] = PackedVector3Array()
					tr[cell[i]].append(Vector3(r[i * 8], r[i * 8 + 1], r[i * 8 + 2]))
			col.trunks = tr
	_save("veg", veg)
