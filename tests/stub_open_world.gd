extends Node3D
## Smallest thing that meets the OpenWorld contract (docs/OPEN_WORLD.md): flat ground with a street grid.
## Only for tests/game_flow_test.gd and tests/world_ui_shots.gd.

signal built
signal progress(p: float)

const TOD := [
	{"sun": Color(1.0, 0.9, 0.7), "e": 1.0, "gain": 0.9, "amb": 0.6, "fogc": Color(0.8, 0.75, 0.7), "dark": false},
	{"sun": Color(0.5, 0.6, 1.0), "e": 0.1, "gain": 0.1, "amb": 0.4, "fogc": Color(0.1, 0.12, 0.2), "dark": true}]
const HALF_W := 5.0
const GRID := 200.0
const R := 3 ## roads at -R..R times GRID
const LOOP := 400.0

## Next build() reports a failure by simply never finishing.
static var broken := false

var track_length := 0.0
var centerline := Curve3D.new()
var sun := DirectionalLight3D.new()
var env := Environment.new()
var _tod := 0

func build() -> void:
	progress.emit(0.1)
	if broken:
		return
	await get_tree().process_frame
	_ground(Vector3(3000, 1, 3000), Vector3(0, -0.55, 0), 3, Color(0.42, 0.36, 0.24))
	for i in range(-R, R + 1):
		_ground(Vector3(HALF_W * 2, 1, GRID * R * 2), Vector3(i * GRID, -0.5, 0), 0, Color(0.16, 0.16, 0.17))
		_ground(Vector3(GRID * R * 2, 1, HALF_W * 2), Vector3(0, -0.5, i * GRID), 0, Color(0.16, 0.16, 0.17))
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.6, 0.7, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	add_child(sun)
	sun.rotation = Vector3(-0.9, 0.5, 0)
	track_length = LOOP * 4.0
	for i in 5:
		centerline.add_point(respawn_transform(i * LOOP).origin)
	progress.emit(1.0)
	built.emit()

func _ground(size: Vector3, at: Vector3, surface: int, color: Color) -> void:
	var b := StaticBody3D.new()
	b.set_meta("surface", surface)
	b.position = at
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	var m := MeshInstance3D.new()
	var q := BoxMesh.new()
	q.size = size
	m.mesh = q
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	m.material_override = mat
	b.add_child(m)
	add_child(b)

func is_open() -> bool: return true
func time_names() -> PackedStringArray: return ["Noon", "Night"]
func is_dark() -> bool: return TOD[_tod].dark
func set_time_of_day(i: int) -> void: _tod = i
func set_quality(_tier: int) -> void: pass
func terrain_height(_p: Vector3) -> float: return 0.0
func in_tunnel(_p: Vector3) -> bool: return false
func is_out_of_world(p: Vector3) -> bool: return p.y < -3.0 or absf(p.x) > 1400.0 or absf(p.z) > 1400.0
func map_bounds() -> Rect2: return Rect2(-1536, -1536, 3072, 3072)
func spawn_transform() -> Transform3D: return respawn_transform(track_length - 14.0)

## The loop runs clockwise round the middle: east along z = -200, south along x = 200, and so on.
func respawn_transform(s: float) -> Transform3D:
	var f := fposmod(s, LOOP * 4.0)
	var side := int(f / LOOP)
	var turn := Basis(Vector3.UP, -side * PI * 0.5)
	return Transform3D(turn * Basis(Vector3.UP, -PI * 0.5), turn * Vector3(f - side * LOOP - LOOP * 0.5, 0.05, -LOOP * 0.5))

func track_position(p: Vector3, _hint: float = -1.0) -> Dictionary:
	var best := {}
	var near := INF
	for side in 4:
		var l := Basis(Vector3.UP, side * PI * 0.5) * p
		var x := clampf(l.x, -LOOP * 0.5, LOOP * 0.5)
		var d := Vector2(l.x - x, l.z + LOOP * 0.5).length()
		if d < near:
			near = d
			best = {"s": fposmod(side * LOOP + x + LOOP * 0.5, LOOP * 4.0), "lateral": l.z + LOOP * 0.5, "width": HALF_W * 2.0}
	return best

func minimap_points() -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in 40:
		var p := respawn_transform(i * LOOP * 0.1).origin
		o.append(Vector2(p.x, p.z))
	return o

func nearest_road(p: Vector3) -> Dictionary:
	var far := GRID * R
	var x := clampf(roundf(p.x / GRID), -R, R) * GRID
	var z := clampf(roundf(p.z / GRID), -R, R) * GRID
	var a := Vector3(x, 0, clampf(p.z, -far, far))
	var b := Vector3(clampf(p.x, -far, far), 0, z)
	var flat := Vector3(p.x, 0, p.z)
	var on_a := flat.distance_to(a) < flat.distance_to(b)
	var q := a if on_a else b
	return {"pos": q, "dir": Vector3.BACK if on_a else Vector3.RIGHT, "width": HALF_W * 2.0, "dist": flat.distance_to(q), "edge": 0}

func road_transform(p: Vector3, facing: Vector3) -> Transform3D:
	var r := nearest_road(p)
	var d: Vector3 = r.dir * (1.0 if (r.dir as Vector3).dot(facing) >= 0.0 else -1.0)
	return Transform3D(Basis.looking_at(d), r.pos + d.cross(Vector3.UP) * 2.5 + Vector3.UP * 0.05)

func map_lines() -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var far := GRID * R
	for i in range(-R, R + 1):
		out.append(PackedVector2Array([Vector2(i * GRID, -far), Vector2(i * GRID, 0), Vector2(i * GRID, far)]))
		out.append(PackedVector2Array([Vector2(-far, i * GRID), Vector2(0, i * GRID), Vector2(far, i * GRID)]))
	return out

func places() -> Array[Dictionary]:
	return [{"name": "Old Market", "transform": road_transform(Vector3(-400, 0, 90), Vector3.FORWARD)},
		{"name": "Harbour Bridge", "transform": road_transform(Vector3(100, 0, 600), Vector3.RIGHT)},
		{"name": "Observatory", "transform": road_transform(Vector3(590, 0, -300), Vector3.BACK)},
		{"name": "North Gate", "transform": road_transform(Vector3(0, 0, -590), Vector3.BACK)}]
