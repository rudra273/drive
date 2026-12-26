extends SceneTree
## build/raw/{kit,veg}.bin -> mesh/*.res and the three shared materials. See build.sh.
const K := "res://worlds/kit_nature/"
var only := PackedStringArray() ## "-- only=hedge,wheat": bake just these pieces and leave every other file alone
func _init() -> void:
	for q in OS.get_cmdline_user_args(): if q.begins_with("only="): only = q.trim_prefix("only=").split(",")
	var mats := {}
	for m: Array in [["village", {"atlas": "village"}], ["veg", {"atlas": "leaves"}], ["impostor", {"atlas": "imp", "atlas_n": "imp_n"}]]:
		var sm := ShaderMaterial.new()
		sm.shader = load(K + "shaders/%s.gdshader" % m[0])
		for t: String in m[1]: sm.set_shader_parameter(t, load(K + "tex/%s.png" % m[1][t]))
		if only.is_empty(): ResourceSaver.save(sm, K + m[0] + ".tres")
		mats[m[0]] = load(K + m[0] + ".tres")
	var dir := DirAccess.open(K + "mesh")
	if only.is_empty(): for old in dir.get_files(): dir.remove(old)
	var total := 0
	var count := 0
	var boxes := {}
	for part: String in ["kit", "veg"]:
		var f := FileAccess.open(K + "build/raw/%s.bin" % part, FileAccess.READ)
		for e: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(K + "build/raw/%s_raw.json" % part)):
			var am := ArrayMesh.new()
			for s: Dictionary in e.s:
				var g := func(k: String) -> PackedByteArray:
					f.seek(int(s[k][0]))
					return f.get_buffer(int(s[k][1]))
				var a := []
				a.resize(Mesh.ARRAY_MAX)
				a[Mesh.ARRAY_VERTEX] = g.call("v").to_vector3_array()
				a[Mesh.ARRAY_NORMAL] = g.call("n").to_vector3_array()
				a[Mesh.ARRAY_TEX_UV] = g.call("u").to_vector2_array()
				a[Mesh.ARRAY_TEX_UV2] = g.call("w").to_vector2_array()
				if part == "kit":     # colours are stored in 8 bit, 0..1; the shader multiplies by 1.7
					var c: PackedColorArray = g.call("c").to_color_array()
					for i in c.size(): c[i] = Color(c[i].r / 1.7, c[i].g / 1.7, c[i].b / 1.7)
					a[Mesh.ARRAY_COLOR] = c
				a[Mesh.ARRAY_INDEX] = g.call("i").to_int32_array()
				if part == "kit":     # corners that agree in everything are shared
					var st := SurfaceTool.new()
					st.create_from_arrays(a)
					st.index()
					st.optimize_indices_for_cache()
					a = st.commit_to_arrays()
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if part == "kit" else 0)
				am.surface_set_material(am.get_surface_count() - 1, mats[s.mat])
			boxes[e.name] = am.get_aabb()
			total += _save(am, e.name); count += 1
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(K + "build/raw/veg_meta.json"))
	for n: String in meta:
		var m: Dictionary = meta[n]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(-0.5, 1, 0), Vector3(0.5, 1, 0), Vector3(0.5, 0, 0)])
		a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
		var sz := PackedVector2Array(); var c0 := PackedFloat32Array(); var c1 := PackedFloat32Array()
		for i in 4:
			sz.append(Vector2(m.size[0], m.size[1]))
			c0.append_array([m.rect[0], m.rect[1], m.rect[2], m.rect[3]])
			c1.append_array([m.center[0], m.center[1], m.y0, 1.0 if n.begins_with("spruce") or n.begins_with("birch") else 0.0])
		a[Mesh.ARRAY_TEX_UV2] = sz
		a[Mesh.ARRAY_CUSTOM0] = c0
		a[Mesh.ARRAY_CUSTOM1] = c1
		a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		am.surface_set_material(0, mats.impostor)
		am.custom_aabb = (boxes[n + "_0"] as AABB).grow(0.8)
		total += _save(am, n + "_imp"); count += 1
	print("baked %d meshes, %.2f MB" % [count, total / 1e6])
	quit()
func _save(am: ArrayMesh, n: String) -> int:
	var p := K + "mesh/%s.res" % n
	if not only.is_empty() and not n.left(n.rfind("_")) in only: return 0
	ResourceSaver.save(am, p, ResourceSaver.FLAG_COMPRESS)
	return FileAccess.get_file_as_bytes(p).size()
