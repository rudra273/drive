extends Node3D
## The road tunnel between two worlds. Every exit of every world uses this one shape, so a car can be moved from one world's
## tunnel into another's without a visible change. World data only says where the mouth is and where it leads.
##
## Seen from the mouth it runs 30 m straight, bends right, swaps to a left bend at SWAP and is closed at LENGTH. The line is
## point-symmetric about SWAP: what lies behind that point in one world is what lies ahead of it in the other.
## Local frame: origin on the floor at the mouth, -Z into the tunnel, level all the way.
const RADIUS := 600.0
const STRAIGHT := 30.0
const EASE := 60.0 ## the bend tightens and opens over this length
const SWAP := 530.0
const LENGTH := 870.0
const HALF_ROAD := 4.0 ## as LINK in worlds/build/owroads.py
const HALF_IN := 5.0 ## as LINK_IN in worlds/build/owutil.py
const WALL := 3.9
const ROOF := 6.65
const KERB := 0.14
const STEP := 10.0
const Common := preload("res://worlds/shaders/link_tunnel.gdshader")

static var _x: PackedFloat64Array ## centre line every metre: right, forward, heading
static var _f: PackedFloat64Array
static var _a: PackedFloat64Array

var link: Dictionary
var open := true ## false: the world behind it is not installed, a barrier closes the mouth
var mat: ShaderMaterial
var _inv: Transform3D

static func _curve(s: float) -> float:
	if s > SWAP: return -_curve(2.0 * SWAP - s)
	return clampf((s - STRAIGHT) / EASE, 0.0, 1.0) * clampf((SWAP - s) / EASE, 0.0, 1.0) / RADIUS

static func _line() -> void:
	if not _x.is_empty(): return
	var x := 0.0; var f := 0.0; var a := 0.0
	for i in int(LENGTH) + 1:
		_x.append(x); _f.append(f); _a.append(a)
		var k := _curve(i + 0.5)
		x += sin(a + k * 0.5); f += cos(a + k * 0.5); a += k

## Local pose of the centre line, s metres from the mouth, -Z into the tunnel.
static func at(s: float) -> Transform3D:
	_line()
	var i := clampi(int(floorf(s)), 0, int(LENGTH) - 1); var u := s - i
	var a := lerpf(_a[i], _a[i + 1], clampf(u, 0.0, 1.0))
	return Transform3D(Basis(Vector3.UP, -a), Vector3(lerpf(_x[i], _x[i + 1], u), 0.0, -lerpf(_f[i], _f[i + 1], u)))

## Metres along the tunnel (x) and to the right of its centre (y) for a point in local space. The line always runs forward, so this is a bisection.
static func locate(p: Vector3) -> Vector2:
	_line()
	var lo := 0; var hi := int(LENGTH)
	if p.z >= 0.0: return Vector2(-p.z, p.x)
	for n in 2: # the second round starts from the foot of the perpendicular
		lo = 0; hi = int(LENGTH)
		var want := -p.z if n == 0 else _want(p)
		while hi - lo > 1:
			var m := (lo + hi) >> 1
			if _f[m] <= want: lo = m
			else: hi = m
		_guess = lo
	var dx := p.x - _x[lo]; var df := -p.z - _f[lo]; var c := cos(_a[lo]); var q := sin(_a[lo])
	return Vector2(lo + dx * q + df * c, dx * c - df * q)
static var _guess := 0
static func _want(p: Vector3) -> float:
	var i := _guess; var c := cos(_a[i]); var q := sin(_a[i])
	return _f[i] + ((p.x - _x[i]) * q + (-p.z - _f[i]) * c) * c

func setup(l: Dictionary, flip: bool, is_open: bool, title: String, prop: ShaderMaterial) -> void:
	link = l; open = is_open
	transform = Transform3D(Basis.looking_at(Vector3(l.dir[0], 0, l.dir[1])), Vector3(l.pos[0], l.pos[1], l.pos[2]))
	_inv = transform.affine_inverse()
	mat = ShaderMaterial.new(); mat.shader = Common
	for k: String in ["ground", "noise_tex", "asphalt"]: mat.set_shader_parameter(k, load("res://world/tex/%s.png" % (k.trim_suffix("_tex"))))
	mat.set_shader_parameter("side_", -1.0 if flip else 1.0)
	_tube(-1.0 if flip else 1.0)
	_signs(title, prop)

## Position of a world point: s, lateral, height above the floor.
func where(p: Vector3) -> Vector3:
	var q := _inv * p; var l := locate(q)
	return Vector3(l.x, l.y, q.y)

func holds(p: Vector3) -> bool:
	var q := _inv * p
	if q.z > 1.5 or q.y < -1.5 or q.y > 7.2 or q.z < -LENGTH or absf(q.x) > LENGTH: return false
	var l := locate(q)
	return l.x > -1.5 and l.x < LENGTH + 1.0 and absf(l.y) < HALF_IN + 1.0

func pose(s: float) -> Transform3D: return transform * at(s)

func _mesh_node(m: Mesh, mt: Material, shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = m; n.material_override = mt; n.cast_shadow = shadow
	n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(n)
	return n

func _solid(surface: int, f: PackedVector3Array) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1; b.collision_mask = 0; b.set_meta("surface", surface); b.name = "Link%d" % surface
	var pm := PhysicsMaterial.new(); pm.friction = 0.25 if surface == 5 else 0.8; b.physics_material_override = pm
	if not f.is_empty():
		var sh := ConcavePolygonShape3D.new(); sh.backface_collision = surface == 5; sh.set_faces(f)
		var o := b.create_shape_owner(b); b.shape_owner_add_shape(o, sh)
	add_child(b)
	return b

## flip: the two ends of a link count the pattern from opposite sides, so the same crack is at the same place in both.
## UV: metres across (along the cross-section on walls), metres from SWAP. UV2: part (0 road, 1 pavement, 2 wall and roof, 3 closed end), height. COLOR.a: daylight from the mouth.
func _tube(sg: float) -> void:
	var prof: Array[Vector2] = [Vector2(-HALF_ROAD, 0), Vector2(0, 0), Vector2(HALF_ROAD, 0)]
	var part := PackedInt32Array([0, 0])
	var arch: Array[Vector2] = [Vector2(HALF_IN, KERB), Vector2(HALF_IN, WALL)]
	for i in range(1, 9): arch.append(Vector2(HALF_IN * cos(PI * i / 8.0), WALL + (ROOF - WALL) * sin(PI * i / 8.0)))
	arch.append(Vector2(-HALF_IN, KERB))
	prof.append_array([Vector2(HALF_ROAD, KERB), Vector2(HALF_IN, KERB)]); part.append_array([1, 1])
	for i in range(1, arch.size()): prof.append(arch[i]); part.append(2)
	prof.append_array([Vector2(-HALF_ROAD, KERB), Vector2(-HALF_ROAD, 0)]); part.append_array([1, 1])
	var rows := int(LENGTH / STEP) + 1
	var v := PackedVector3Array(); var nn := PackedVector3Array(); var tt := PackedFloat32Array(); var uv := PackedVector2Array(); var u2 := PackedVector2Array(); var col := PackedColorArray(); var ix := PackedInt32Array()
	var faces := [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	var run := 0.0; var on_wall := false; var girth := 0.0 # length of walls and roof across
	for i in arch.size() - 1: girth += arch[i].distance_to(arch[i + 1])
	for q in prof.size() - 1:
		var a := prof[q]; var b := prof[q + 1]; var d := (b - a).normalized(); var w := a.distance_to(b)
		var flat_n := Vector2(-d.y, d.x) # to the left of the walk round the section: inwards
		var across := part[q] < 2
		if not across and not on_wall: on_wall = true; run = -girth * 0.5 # the wall pattern is centred on the crown, so it survives the flip
		var o := v.size()
		for r in rows:
			var s := r * STEP; var x := at(s); var day := clampf(1.0 - s / 95.0, 0.0, 1.0)
			for e in 2:
				var c := a if e == 0 else b
				var n := flat_n
				if part[q] == 2 and c.y >= WALL - 0.01: n = Vector2(-c.x / HALF_IN, -(c.y - WALL) / (ROOF - WALL) * 0.8).normalized() # the arch is round
				v.append(x * Vector3(c.x, c.y, 0)); nn.append(x.basis * Vector3(n.x, n.y, 0))
				var t := -x.basis.z; tt.append_array([t.x, t.y, t.z, 1.0])
				uv.append(Vector2(c.x if across else run + w * e, s - SWAP) * sg); u2.append(Vector2(part[q], c.y)); col.append(Color(1, 1, 1, day))
		if not across: run += w
		for r in rows - 1:
			var i := o + r * 2
			var tri := [i, i + 2, i + 3, i, i + 3, i + 1] # clockwise from inside
			ix.append_array(tri)
			for k: int in tri: faces[part[q]].append(v[k])
	# closed end
	var x := at(LENGTH); var o := v.size()
	for c: Vector2 in [Vector2(-HALF_IN, 0), Vector2(HALF_IN, 0), Vector2(HALF_IN, ROOF), Vector2(-HALF_IN, ROOF)]:
		v.append(x * Vector3(c.x, c.y, 0)); nn.append(x.basis.z); tt.append_array([1.0, 0.0, 0.0, 1.0]); uv.append(c); u2.append(Vector2(3, c.y)); col.append(Color(1, 1, 1, 0))
	var end := [o, o + 2, o + 1, o, o + 3, o + 2]
	ix.append_array(end)
	for k: int in end: faces[2].append(v[k])
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = nn; arr[Mesh.ARRAY_TANGENT] = tt; arr[Mesh.ARRAY_TEX_UV] = uv; arr[Mesh.ARRAY_TEX_UV2] = u2; arr[Mesh.ARRAY_COLOR] = col; arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mesh_node(m, mat, GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED).name = "Tube"
	for i in 3: _solid([0, 1, 5][i], faces[i])

# ---------------------------------------------------------------- signs

func _quad(m: SurfaceTool, pts: PackedVector2Array, z: float, c: Color, x: Transform3D) -> void:
	for i in range(1, pts.size() - 1):
		for q: Vector2 in [pts[0], pts[i], pts[i + 1]]: m.set_color(c); m.set_normal(x.basis.z); m.add_vertex(x * Vector3(q.x, q.y, z))

func _rect(m: SurfaceTool, r: Rect2, z: float, c: Color, x: Transform3D, back := false) -> void:
	var p := PackedVector2Array([r.position, Vector2(r.position.x, r.end.y), r.end, Vector2(r.end.x, r.position.y)]) # clockwise from the front
	if back: p.reverse(); x = Transform3D(x.basis, x.origin)
	_quad(m, p, z, c, x)

func _text(m: SurfaceTool, s: String, at_: Vector2, h: float, z: float, c: Color, x: Transform3D) -> float:
	var t := TextMesh.new(); t.font = ThemeDB.fallback_font; t.text = s; t.font_size = 48; t.pixel_size = h / 48.0 * 1.38; t.depth = 0.0; t.curve_step = 6.0
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT; t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if t.get_surface_count() == 0: return 0.0
	var a := t.surface_get_arrays(0); var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix := PackedInt32Array(a[Mesh.ARRAY_INDEX]) if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	for k in 2: # twice, a little apart: bolder strokes (TextMesh cannot triangulate an emboldened font)
		for i: int in ix: m.set_color(c); m.set_normal(x.basis.z); m.add_vertex(x * Vector3(v[i].x + at_.x + k * h * 0.035, v[i].y + at_.y, z + k * 0.001))
	return t.get_aabb().size.x

## Direction boards: green with a white edge on two steel posts, lit at night like the other signs (vertex alpha under 1 glows).
func _signs(title: String, prop: ShaderMaterial) -> void:
	var m := SurfaceTool.new(); m.begin(Mesh.PRIMITIVE_TRIANGLES)
	const WHITE := Color(0.90, 0.91, 0.88, 0.75); const GREEN := Color(0.05, 0.27, 0.16, 0.75); const STEEL := Color(0.60, 0.61, 0.62); const BACK := Color(0.45, 0.46, 0.47); const RED := Color(0.75, 0.10, 0.07, 0.75)
	var probe := SurfaceTool.new(); probe.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tw := maxf(_text(probe, title, Vector2.ZERO, 0.42, 0.0, WHITE, Transform3D.IDENTITY), 1.0)
	var posts := _solid(5, PackedVector3Array()); posts.name = "Signs"
	for g: Dictionary in link.signs:
		var w := tw + 1.75; var h := 1.15; var y0 := 2.05
		var x := _inv * Transform3D(Basis.looking_at(-Vector3(g.d[0], 0, g.d[1])), Vector3(g.p[0], maxf(g.p[1], g.road - 0.4), g.p[2]))
		x = x * Transform3D(Basis.IDENTITY, Vector3(w * 0.5 - 0.9, 0, 0)) # the board grows away from the road
		_rect(m, Rect2(-w * 0.5, y0, w, h), 0.0, WHITE, x); _rect(m, Rect2(-w * 0.5 + 0.05, y0 + 0.05, w - 0.1, h - 0.1), 0.006, GREEN, x); _rect(m, Rect2(-w * 0.5, y0, w, h), -0.02, BACK, x, true)
		var left: bool = int(g.arrow) < 0
		var c := Vector2((-1.0 if left else 1.0) * (w * 0.5 - 0.62), y0 + h * 0.5); var rot := [PI * 0.5, 0.0, -PI * 0.5][int(g.arrow) + 1] as float
		for poly: PackedVector2Array in [PackedVector2Array([Vector2(-0.07, -0.36), Vector2(-0.07, 0.1), Vector2(0.07, 0.1), Vector2(0.07, -0.36)]), PackedVector2Array([Vector2(-0.27, 0.06), Vector2(0, 0.38), Vector2(0.27, 0.06)])]:
			var pts := PackedVector2Array()
			for q in poly: pts.append(q.rotated(rot) + c)
			_quad(m, pts, 0.012, WHITE, x)
		_text(m, title, Vector2(-w * 0.5 + (1.3 if left else 0.42), y0 + h * 0.5), 0.42, 0.012, WHITE, x)
		if not open: # a red bar across the name
			var bar := PackedVector2Array([Vector2(-w * 0.42, y0 + 0.12), Vector2(-w * 0.42, y0 + 0.26), Vector2(w * 0.42, y0 + h - 0.12), Vector2(w * 0.42, y0 + h - 0.26)])
			_quad(m, bar, 0.018, RED, x)
		for sd: float in [-0.32, 0.32]:
			for k in 4: # four sides of a square post
				var b := x * Transform3D(Basis(Vector3.UP, k * PI * 0.5), Vector3(sd * w, 0, -0.07))
				_rect(m, Rect2(-0.045, -0.7, 0.09, y0 + h + 0.55), 0.045, STEEL, b)
			var cy := CylinderShape3D.new(); cy.radius = 0.07; cy.height = 3.0
			var o := posts.create_shape_owner(posts); posts.shape_owner_add_shape(o, cy); posts.shape_owner_set_transform(o, x * Transform3D(Basis.IDENTITY, Vector3(sd * w, 1.5, -0.07)))
	if not open: # red and white barrier across the mouth
		for i in 10:
			var c := RED if i % 2 == 0 else WHITE
			_rect(m, Rect2(-HALF_IN + i, 0.0, 1.0, 1.05), 0.0, c, Transform3D(Basis.IDENTITY, Vector3(0, 0, -4.0)))
			_rect(m, Rect2(-HALF_IN + i, 0.0, 1.0, 1.05), 0.0, c, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -4.4)))
		_rect(m, Rect2(-HALF_IN, -0.2, HALF_IN * 2.0, 0.4), 0.0, WHITE, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 1.05, -4.2)))
		var bx := BoxShape3D.new(); bx.size = Vector3(HALF_IN * 2.0, ROOF, 0.4)
		var o := posts.create_shape_owner(posts); posts.shape_owner_add_shape(o, bx); posts.shape_owner_set_transform(o, Transform3D(Basis.IDENTITY, Vector3(0, ROOF * 0.5, -4.2)))
	_mesh_node(m.commit(), prop, GeometryInstance3D.SHADOW_CASTING_SETTING_ON).name = "SignMesh"
