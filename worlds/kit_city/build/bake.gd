extends SceneTree
## build/raw/kit.bin -> mesh/*.res and the shared materials. See build.sh.
const K := "res://worlds/kit_city/"
func _init() -> void:
	var mats := {}
	for m: Array in [["facade", "facade", {"atlas": "facade", "mask": "facade_m"}], ["facade_low", "facade_low", {"atlas": "facade", "mask": "facade_m"}], ["street", "street", {"atlas": "street"}], ["cutout", "cutout", {"atlas": "cutout"}], ["halo", "halo", {}]]:
		var sm := ShaderMaterial.new()
		sm.shader = load(K + "shaders/%s.gdshader" % m[1])
		for t: String in m[2]: sm.set_shader_parameter(t, load(K + "tex/%s.png" % m[2][t]))
		ResourceSaver.save(sm, K + m[0] + ".tres")
		mats[m[0]] = load(K + m[0] + ".tres")
	var f := FileAccess.open(K + "build/raw/kit.bin", FileAccess.READ)
	var total := 0
	var dir := DirAccess.open(K + "mesh")
	for old in dir.get_files(): dir.remove(old)
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(K + "build/raw/kit_raw.json"))
	for e: Dictionary in list:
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
			if s.mat != "cutout" and s.mat != "halo": a[Mesh.ARRAY_TEX_UV2] = g.call("w").to_vector2_array()
			a[Mesh.ARRAY_COLOR] = g.call("c").to_color_array()
			a[Mesh.ARRAY_INDEX] = g.call("i").to_int32_array()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES if s.mat == "facade" else 0)
			am.surface_set_material(am.get_surface_count() - 1, mats[s.mat])
		var p := K + "mesh/%s.res" % e.name
		if e.name.begins_with("lamp_halo"): am.custom_aabb = AABB(Vector3(-4, -4, -4), Vector3(8, 8, 8))
		ResourceSaver.save(am, p, ResourceSaver.FLAG_COMPRESS)
		total += FileAccess.get_file_as_bytes(p).size()
	print("baked %d meshes, %.2f MB" % [list.size(), total / 1e6])
	quit()
