extends SceneTree
## build/raw/trees.bin -> mesh/*.res. See build.sh.
const K := "res://worlds/kit_trees/"
func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(K + "mesh"))
	var f := FileAccess.open(K + "build/raw/trees.bin", FileAccess.READ)
	for e: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(K + "build/raw/trees.json")):
		var g := func(k: String) -> PackedByteArray:
			f.seek(int(e[k][0]))
			return f.get_buffer(int(e[k][1]))
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = g.call("v").to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = g.call("n").to_vector3_array()
		a[Mesh.ARRAY_TEX_UV] = g.call("u").to_vector2_array()
		a[Mesh.ARRAY_TEX_UV2] = g.call("w").to_vector2_array()
		a[Mesh.ARRAY_INDEX] = g.call("i").to_int32_array()
		var st := SurfaceTool.new()
		st.create_from_arrays(a)
		st.index()
		st.optimize_indices_for_cache()
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays(), [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		var p := K + "mesh/%s.res" % e.name
		print(p, " ", error_string(ResourceSaver.save(m, p, ResourceSaver.FLAG_COMPRESS)), " ", FileAccess.get_file_as_bytes(p).size() / 1024, " kB")
	quit()
