extends RefCounted
## Turns road centrelines into one flat mesh in world metres (x right, z down), built once per world.
## Whoever shows it only moves, turns and scales the node: one draw call and no rebuilding while driving.

## Line widths are in metres, set per material. Vertex alpha says what a vertex belongs to; UV points outwards from the line.
const SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform float road = 7.0;
uniform float casing = 5.0;
uniform float dot = 26.0;
void vertex() {
	float kind = COLOR.a;
	float w = kind > 0.9 ? road : kind > 0.6 ? road + casing : kind > 0.4 ? dot : dot + casing;
	VERTEX += UV * w;
	COLOR.a = kind > 0.9 ? 1.0 : kind > 0.6 ? 0.85 : 1.0;
}
void fragment() {
	float e = length(UV);
	COLOR.a *= clamp((1.0 - e) / max(fwidth(e), 0.0001), 0.0, 1.0);
}
"""
const FILL := 1.0
const CASING := 0.75
const DOT := 0.5
const DOT_CASING := 0.25
## Points closer than this to a straight line are left out.
const TOLERANCE := 1.2

static var _shader: Shader

static func material(road_m: float, casing_m: float, dot_m: float) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("road", road_m)
	m.set_shader_parameter("casing", casing_m)
	m.set_shader_parameter("dot", dot_m)
	return m

## spots: drawn as dots on top, in dot_color.
static func build(lines: Array[PackedVector2Array], color: Color, ink: Color, spots := PackedVector2Array(), dot_color := Color.WHITE) -> ArrayMesh:
	var b := Builder.new()
	var thin: Array[PackedVector2Array] = []
	var ends := {}
	for l in lines:
		if l.size() < 2:
			continue
		var t := simplify(l)
		thin.append(t)
		ends[t[0].snappedf(4.0)] = t[0]
		ends[t[t.size() - 1].snappedf(4.0)] = t[t.size() - 1]
	for pass_color: Color in [Color(ink, CASING), Color(color, FILL)]:
		for l in thin:
			b.strip(l, pass_color)
		for p: Vector2 in ends.values():
			b.disc(p, pass_color, 8)
	for p in spots:
		b.disc(p, Color(ink, DOT_CASING), 16)
		b.disc(p, Color(dot_color, DOT), 16)
	return b.commit()

## Douglas-Peucker without recursion.
static func simplify(l: PackedVector2Array) -> PackedVector2Array:
	var keep := PackedByteArray()
	keep.resize(l.size())
	keep[0] = 1
	keep[l.size() - 1] = 1
	var todo: Array[Vector2i] = [Vector2i(0, l.size() - 1)]
	while not todo.is_empty():
		var r: Vector2i = todo.pop_back()
		var far := TOLERANCE
		var at := -1
		for i in range(r.x + 1, r.y):
			var d := l[i].distance_to(Geometry2D.get_closest_point_to_segment(l[i], l[r.x], l[r.y]))
			if d > far:
				far = d
				at = i
		if at > 0:
			keep[at] = 1
			todo.append(Vector2i(r.x, at))
			todo.append(Vector2i(at, r.y))
	var out := PackedVector2Array()
	for i in l.size():
		if keep[i]:
			out.append(l[i])
	return out

class Builder:
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()

	func strip(l: PackedVector2Array, col: Color) -> void:
		var n := l.size()
		for i in n:
			var a := (l[i] - l[maxi(i - 1, 0)]).normalized()
			var b := (l[mini(i + 1, n - 1)] - l[i]).normalized()
			var side := (a + b).normalized().orthogonal()
			for s: float in [1.0, -1.0]:
				v.append(l[i])
				uv.append(side * s)
				c.append(col)
			if i > 0:
				var o := v.size() - 4
				idx.append_array([o, o + 1, o + 2, o + 2, o + 1, o + 3])

	func disc(p: Vector2, col: Color, sides: int) -> void:
		var o := v.size()
		v.append(p)
		uv.append(Vector2.ZERO)
		c.append(col)
		for i in sides:
			v.append(p)
			uv.append(Vector2.from_angle(TAU * i / sides))
			c.append(col)
			idx.append_array([o, o + 1 + i, o + 1 + (i + 1) % sides])

	func commit() -> ArrayMesh:
		var m := ArrayMesh.new()
		if v.is_empty():
			return m
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = idx
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m
