extends Control
## The full map of an open world: roads, numbered places and the car. North is up. Drawn once each time it opens.

signal place_picked(i: int)

const UI := preload("res://ui/apex_ui.gd")
const RoadMap := preload("res://ui/road_map.gd")
const REACH := 60.0 ## how close to a pin a finger counts as on it

var _net := MeshInstance2D.new()
var _route := MeshInstance2D.new()
var _guide := MeshInstance2D.new()
var _pins := Node2D.new()
var _goal := Vector2.INF
var _bounds := Rect2()
var _spots := PackedVector2Array()
var _car := Transform2D()
var _k := 1.0
var _pickable := true
var _rivals := PackedVector2Array()

func _ready() -> void:
	clip_contents = true
	for m: Node2D in [_net, _route, _guide, _pins]:
		add_child(m)
	_pins.draw.connect(_draw_pins)
	resized.connect(_place)

func set_world(net: ArrayMesh, route: ArrayMesh, bounds: Rect2, spots: PackedVector2Array) -> void:
	_net.mesh = net
	_route.mesh = route
	_bounds = bounds
	_spots = spots
	_place()

## car: map position and heading. picking: places can be travelled to. rivals: positions in a race.
func show_car(car: Transform2D, route_on: bool, picking: bool, rivals := PackedVector2Array()) -> void:
	_rivals = rivals
	_car = car
	_route.visible = route_on
	_pickable = picking
	_place()

## The way of a journey and where it leads. null and Vector2.INF take it away.
func show_goal(way: ArrayMesh, goal: Vector2) -> void:
	_guide.mesh = way
	_goal = goal
	_place()

func _place() -> void:
	if _bounds.size.x < 1.0 or _bounds.size.y < 1.0 or size.x < 1.0:
		return
	var room := size - Vector2(56, 56)
	_k = minf(room.x / _bounds.size.x, room.y / _bounds.size.y)
	for m: MeshInstance2D in [_net, _route, _guide]:
		m.scale = Vector2.ONE * _k
		m.position = size * 0.5 - _bounds.get_center() * _k
	var px := 1.0 / _k
	_net.material = RoadMap.material(2.6 * px, 2.0 * px, 0.0)
	_route.material = RoadMap.material(3.6 * px, 1.6 * px, 0.0)
	_guide.material = _route.material
	queue_redraw()
	_pins.queue_redraw()

func at(world: Vector2) -> Vector2:
	return size * 0.5 + (world - _bounds.get_center()) * _k

func _draw() -> void:
	draw_style_box(UI.box(UI.SOLID, 14), Rect2(Vector2.ZERO, size))
	# A square every 500 m, to judge distances by.
	var c := _bounds.get_center().snappedf(500.0)
	for i in range(-8, 9):
		var p := at(c + Vector2(i, i) * 500.0)
		draw_line(Vector2(p.x, 0), Vector2(p.x, size.y), Color(1, 1, 1, 0.045), 1.0)
		draw_line(Vector2(0, p.y), Vector2(size.x, p.y), Color(1, 1, 1, 0.045), 1.0)

func _draw_pins() -> void:
	var f := UI.font(700)
	for i in _spots.size():
		var p := at(_spots[i])
		_pins.draw_circle(p, 19.0, UI.INK, true, -1.0, true)
		_pins.draw_circle(p, 16.0, UI.ACCENT if _pickable else UI.MUTED, true, -1.0, true)
		_pins.draw_string(f, p + Vector2(-20, 8), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 40, 23, UI.INK)
	if _goal != Vector2.INF:
		var g := at(_goal)
		_pins.draw_circle(g, 27.0, UI.INK, true, -1.0, true)
		_pins.draw_arc(g, 23.0, 0.0, TAU, 40, UI.ACCENT, 5.0, true)
		_pins.draw_circle(g, 11.0, UI.ACCENT, true, -1.0, true)
	for r in _rivals:
		_pins.draw_circle(at(r), 11.0, UI.INK, true, -1.0, true)
		_pins.draw_circle(at(r), 8.0, UI.RIVAL, true, -1.0, true)
	_pins.draw_set_transform(at(_car.origin), _car.get_rotation())
	_pins.draw_circle(Vector2.ZERO, 17.0, UI.INK, true, -1.0, true)
	_pins.draw_colored_polygon(PackedVector2Array([Vector2(0, -15), Vector2(10, 11), Vector2(0, 5.5), Vector2(-10, 11)]), UI.TEXT)
	_pins.draw_set_transform(Vector2.ZERO)

func _gui_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if b == null or b.pressed or b.button_index != MOUSE_BUTTON_LEFT or not _pickable:
		return
	var best := -1
	var near := REACH
	for i in _spots.size():
		var d := at(_spots[i]).distance_to(b.position)
		if d < near:
			near = d
			best = i
	if best >= 0:
		accept_event()
		place_picked.emit(best)
