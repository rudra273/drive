extends SceneTree
## worlds/build/raw/<id>.{bin,json} -> worlds/<id>/world.res.  tools/heavy.sh godot --headless -s res://worlds/build/bake.gd -- <id>
const RAW := "res://worlds/build/raw/"
const WD := preload("res://worlds/open_world_data.gd")
var f: FileAccess

func _dec(v: Variant) -> Variant:
	if v is Array:
		var o := []
		for q: Variant in v: o.append(_dec(q))
		return o
	if v is Dictionary:
		if v.has("__a"): return _arr(v["__a"])
		if v.has("__m"): return _mesh(v["__m"], v.z)
		var o := {}
		for k: String in v: o[k] = _dec(v[k])
		return o
	if v is float and v == floorf(v) and absf(v) < 1e9: return v
	return v

func _arr(e: Array) -> Variant:
	f.seek(int(e[0]))
	var b := f.get_buffer(int(e[1]))
	match e[2]:
		"v3": return b.to_vector3_array()
		"v2": return b.to_vector2_array()
		"col": return b.to_color_array()
		"f": return b.to_float32_array()
		"i": return b.to_int32_array()
	return b

func _mesh(e: Dictionary, compress: bool) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _arr(e.v["__a"])
	a[Mesh.ARRAY_INDEX] = _arr(e.i["__a"])
	if e.has("n"): a[Mesh.ARRAY_NORMAL] = _arr(e.n["__a"])
	if e.has("uv"): a[Mesh.ARRAY_TEX_UV] = _arr(e.uv["__a"])
	if e.has("uv2"): a[Mesh.ARRAY_TEX_UV2] = _arr(e.uv2["__a"])
	if e.has("c"): a[Mesh.ARRAY_COLOR] = _arr(e.c["__a"])
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if compress else 0)
	return m

func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var id: String = OS.get_cmdline_user_args()[0]
	f = FileAccess.open(RAW + id + ".bin", FileAccess.READ)
	var d: Dictionary = _dec(JSON.parse_string(FileAccess.get_file_as_string(RAW + id + ".json")))
	# heights: 16 bit split over two png channels, one image per level (1024 .. 32)
	var lv := []
	for i in d.height.size():
		var n: int = 1024 >> i
		var im := Image.create_from_data(n, n, false, Image.FORMAT_RG8, d.height[i])
		im.convert(Image.FORMAT_RGB8)
		lv.append(im.save_png_to_buffer())
	d.height = lv
	d.surface = Image.create_from_data(1024, 1024, false, Image.FORMAT_L8, d.surface).save_png_to_buffer()
	for k: Dictionary in d.kinds:
		var l := []
		for q: Variant in k.lods: l.append(_ref(q) if q is String else q)
		k.lods = l
	for c: Dictionary in d.covers: if c.mesh is String: c.mesh = _ref(c.mesh)
	var r := WD.new()
	r.d = d
	var out := "res://worlds/%s/world.res" % id
	var err := ResourceSaver.save(r, out, ResourceSaver.FLAG_COMPRESS)
	print("%s %s %.2f MB, %d ms" % [out, error_string(err), FileAccess.get_file_as_bytes(out).size() / 1e6, Time.get_ticks_msec() - t0])
	for k: String in d:
		var q := WD.new(); q.d = {k: d[k]}
		ResourceSaver.save(q, "user://_part.res", ResourceSaver.FLAG_COMPRESS)
		var z := FileAccess.get_file_as_bytes("user://_part.res").size()
		if z > 40000: print("   %-10s %.2f MB" % [k, z / 1e6])
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_part.res"))
	quit()

## "res://file.res" is kept as a path (loaded at run time, shared between worlds). "res://file.res:key" copies one mesh out of a baked dictionary.
func _ref(s: String) -> Variant:
	var i := s.rfind(":")
	if i < 6: return s
	return load(s.left(i)).d.mesh[s.substr(i + 1)]
