extends SceneTree
## worlds/build/raw/traffic.{bin,json} -> game/traffic/traffic.res, see traffic.sh
const RAW := "res://worlds/build/raw/traffic"
var f: FileAccess

func _arr(e: Array, kind: String) -> Variant:
	f.seek(int(e[0]))
	var b := f.get_buffer(int(e[1]))
	return b.to_vector3_array() if kind == "v3" else b.to_vector2_array() if kind == "v2" else b.to_color_array() if kind == "col" else b.to_int32_array()

func _dec(v: Variant) -> Variant:
	if v is Array:
		return (v as Array).map(_dec)
	if v is Dictionary and v.has("__m"):
		var e: Dictionary = v["__m"]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		for k: Array in [["v", Mesh.ARRAY_VERTEX], ["n", Mesh.ARRAY_NORMAL], ["uv", Mesh.ARRAY_TEX_UV], ["uv2", Mesh.ARRAY_TEX_UV2], ["c", Mesh.ARRAY_COLOR], ["i", Mesh.ARRAY_INDEX]]:
			a[k[1]] = _arr(e[k[0]]["__a"], e[k[0]]["__a"][2])
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return m
	if v is Dictionary:
		var o := {}
		for k: String in v:
			o[k] = _dec(v[k])
		return o
	return v

func _init() -> void:
	f = FileAccess.open(RAW + ".bin", FileAccess.READ)
	var r := OpenWorldData.new()
	r.d = _dec(JSON.parse_string(FileAccess.get_file_as_string(RAW + ".json")))
	print("saved ", error_string(ResourceSaver.save(r, "res://game/traffic/traffic.res", ResourceSaver.FLAG_COMPRESS)))
	quit()
