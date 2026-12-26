class_name CityKit
## Seed for building number i. The shader works in steps of 1/256, so that every LOD and merged mesh agrees.
static func seed_of(i: int) -> float: return float((i * 97) % 255 + 1) / 256.0

## Merges placed buildings into one mesh (one draw call) that keeps every building's own tint and lit windows.
## items: [{"mesh": ArrayMesh, "transform": Transform3D, "seed": float 0..1}], all standing on about y = 0 of the result.
static func merge(items: Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var u := PackedVector2Array()
	var w := PackedVector2Array()
	var c := PackedColorArray()
	var s := PackedFloat32Array()
	var ix := PackedInt32Array()
	for it: Dictionary in items:
		var t: Transform3D = it.transform
		var a: Array = (it.mesh as ArrayMesh).surface_get_arrays(0)
		var base := v.size()
		for p: Vector3 in a[Mesh.ARRAY_VERTEX]: v.append(t * p)
		for p: Vector3 in a[Mesh.ARRAY_NORMAL]: n.append((t.basis * p).normalized())
		u.append_array(a[Mesh.ARRAY_TEX_UV])
		w.append_array(a[Mesh.ARRAY_TEX_UV2])
		c.append_array(a[Mesh.ARRAY_COLOR])
		for i: int in a[Mesh.ARRAY_INDEX]: ix.append(base + i)
		var seed_value: float = it.seed
		for i in v.size() - base: s.append(seed_value)
	var o := []
	o.resize(Mesh.ARRAY_MAX)
	o[Mesh.ARRAY_VERTEX] = v; o[Mesh.ARRAY_NORMAL] = n; o[Mesh.ARRAY_TEX_UV] = u; o[Mesh.ARRAY_TEX_UV2] = w
	o[Mesh.ARRAY_COLOR] = c; o[Mesh.ARRAY_CUSTOM0] = s; o[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, o, [], {}, Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	m.surface_set_material(0, (items[0].mesh as ArrayMesh).surface_get_material(0))
	return m
