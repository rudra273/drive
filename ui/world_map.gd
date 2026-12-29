extends Control
## The full map of a world: roads, numbered places and the car. North is up. A tap picks a point; two fingers or the buttons
## make it bigger, and then one finger moves it.

signal point_picked(at: Vector2)

const UI := preload("res://ui/apex_ui.gd")
const RoadMap := preload("res://ui/road_map.gd")
const REACH := 34.0 ## how close to a pin a finger counts as on it
const CLOSEST := 6.0
const SLACK := 16.0 ## a finger that moves no further than this has tapped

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
var _zoom := 1.0
var _middle := Vector2.ZERO ## map point in the middle
var _fingers := {}
var _moved := 0.0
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
	_middle = bounds.get_center()
	_zoom = 1.0
	_spots = spots
	_place()

## whole: all of it again, not the part looked at last. car: map position and heading. picking: places can be travelled to. rivals: positions in a race.
func show_car(car: Transform2D, route_on: bool, picking: bool, rivals := PackedVector2Array(), whole := true) -> void:
	_rivals = rivals
	_car = car
	_route.visible = route_on
	_pickable = picking
	if whole:
		_zoom = 1.0
		_middle = _bounds.get_center()
		_fingers.clear()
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
	_k = minf(room.x / _bounds.size.x, room.y / _bounds.size.y) * _zoom
	# No further than the roads go.
	var free := ((_bounds.size - room / _k) * 0.5).max(Vector2.ZERO)
	_middle = _middle.clamp(_bounds.get_center() - free, _bounds.get_center() + free)
	for m: MeshInstance2D in [_net, _route, _guide]:
		m.scale = Vector2.ONE * _k
		m.position = size * 0.5 - _middle * _k
	var px := 1.0 / _k
	_net.material = RoadMap.material(2.6 * px, 2.0 * px, 0.0)
	_route.material = RoadMap.material(3.6 * px, 1.6 * px, 0.0)
	_guide.material = _route.material
	queue_redraw()
	_pins.queue_redraw()

func at(world: Vector2) -> Vector2:
	return size * 0.5 + (world - _middle) * _k

func world_at(p: Vector2) -> Vector2:
	return _middle + (p - size * 0.5) / _k

## about: the place on the screen that stays where it is, else the car's point or the middle.
func zoom_by(f: float, about := Vector2.INF) -> void:
	if about == Vector2.INF:
		about = at(_goal) if _goal != Vector2.INF else at(_car.origin)
		if not Rect2(Vector2.ZERO, size).has_point(about):
			about = size * 0.5
	var keep := world_at(about)
	_zoom = clampf(_zoom * f, 1.0, CLOSEST)
	_place()
	_middle = keep - (about - size * 0.5) / _k
	_place()

func _draw() -> void:
	draw_style_box(UI.box(UI.SOLID, 14), Rect2(Vector2.ZERO, size))
	# A square every 500 m, to judge distances by.
	var c := _middle.snappedf(500.0)
	for i in range(-9, 10):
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
	if event is InputEventScreenTouch:
		_finger(event.index, event.position, event.pressed and not event.canceled, event.canceled)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event.device == InputEvent.DEVICE_ID_EMULATION: # the same finger again
		return
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_finger(-1, event.position, event.pressed, false)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom_by(1.2 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2, event.position)
	elif event is InputEventMouseMotion:
		_drag(-1, event.position)
	else:
		return
	accept_event()

func _finger(id: int, p: Vector2, down: bool, off: bool) -> void:
	if down:
		if _fingers.is_empty():
			_moved = 0.0
		else:
			_moved = INF # two fingers never tap
		_fingers[id] = p
	elif _fingers.erase(id) and _fingers.is_empty() and _moved <= SLACK and not off and _bounds.has_area():
		var to := world_at(p)
		var near := REACH
		for q in _spots:
			if at(q).distance_to(p) < near:
				near = at(q).distance_to(p)
				to = q
		point_picked.emit(to)

func _drag(id: int, p: Vector2) -> void:
	if not _fingers.has(id):
		return
	var was: Vector2 = _fingers[id]
	_fingers[id] = p
	_moved += was.distance_to(p)
	if _moved <= SLACK:
		return
	if _fingers.size() == 1:
		_middle -= (p - was) / _k
		_place()
		return
	for o: int in _fingers:
		if o != id:
			var other: Vector2 = _fingers[o]
			zoom_by(p.distance_to(other) / maxf(was.distance_to(other), 1.0), (p + other) * 0.5)
			return
