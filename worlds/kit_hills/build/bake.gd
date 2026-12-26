extends SceneTree
## build/raw/kit.bin -> mesh/*.res and the shared material hills.tres. See build.sh.
const K := "res://worlds/kit_hills/"
func _init() -> void:
	var sm := ShaderMaterial.new()
	sm.shader = load(K + "shaders/hill.gdshader")
	sm.set_shader_parameter("atlas", load(K + "tex/hills.png"))
	ResourceSaver.save(sm, K + "hills.tres")
	var mat: Material = load(K + "hills.tres")
	var dir := DirAccess.open(K + "mesh")
	for old in dir.get_files(): dir.remove(old)
	var total := 0
	var count := 0
	var f := FileAccess.open(K + "build/raw/kit.bin", FileAccess.READ)
	for e: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(K + "build/raw/kit_raw.json")):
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
			var c: PackedColorArray = g.call("c").to_color_array() # stored in 8 bit, 0..1; the shader multiplies by 1.7
			for i in c.size(): c[i] = Color(c[i].r / 1.7, c[i].g / 1.7, c[i].b / 1.7)
			a[Mesh.ARRAY_COLOR] = c
			a[Mesh.ARRAY_INDEX] = g.call("i").to_int32_array()
			var st := SurfaceTool.new() # corners that agree in everything are shared
			st.create_from_arrays(a)
			st.index()
			st.optimize_indices_for_cache()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			am.surface_set_material(am.get_surface_count() - 1, mat)
		var p := K + "mesh/%s.res" % e.name
		ResourceSaver.save(am, p, ResourceSaver.FLAG_COMPRESS)
		total += FileAccess.get_file_as_bytes(p).size(); count += 1
	print("baked %d meshes, %.2f MB" % [count, total / 1e6])
	quit()
