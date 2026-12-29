extends RefCounted
## Finds the way along the roads of an open world and follows the car on it. Made from map_lines() alone: roads that share an end are
## joined there. Points are map points, x and z in metres.

## Ends closer than this are one junction, m.
const JOIN := 7.0
## Narrower roads are tracks: a longer way round on asphalt is preferred to them.
const TRACK := 6.9

var points := PackedVector2Array()
## Metres to the end from each point.
var left := PackedFloat32Array()
var i := 0 ## the point the car is at

var _lines: Array[PackedVector2Array] = []
var _length := PackedFloat32Array()
var _cost := PackedFloat32Array()
var _ends: Array[Vector2i] = []
var _nodes := PackedVector2Array()
var _arms: Array[PackedInt32Array] = []

## rough: how many times longer a metre of track counts, 1 for a vehicle that does not mind.
func setup(lines: Array[PackedVector2Array], world: Node3D, rough: float) -> void:
	var open := world.has_method("nearest_road") # a closed circuit has the one road
	for l in lines:
		if l.size() < 2:
			l = PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
		var sum := 0.0
		for k in l.size() - 1:
			sum += l[k].distance_to(l[k + 1])
		_lines.append(l)
		_length.append(sum)
		var mid := l[l.size() / 2]
		var r: Dictionary = {} if not open else world.nearest_road(Vector3(mid.x, world.terrain_height(Vector3(mid.x, 0, mid.y)), mid.y))
		_cost.append(sum * (rough if float(r.get("width", 9.0)) < TRACK else 1.0))
		var e := Vector2i(_node(l[0]), _node(l[l.size() - 1]))
		_ends.append(e)
		_arms[e.x].append(_lines.size() - 1)
		_arms[e.y].append(_lines.size() - 1)

func _node(p: Vector2) -> int:
	for k in _nodes.size():
		if _nodes[k].distance_squared_to(p) < JOIN * JOIN:
			return k
	_nodes.append(p)
	_arms.append(PackedInt32Array())
	return _nodes.size() - 1

## Plans the way. hint_a and hint_b: road index of either end if known, else -1. False when the roads do not join; points is then the
## straight line.
func plan(a: Vector2, b: Vector2, hint_a: int = -1, hint_b: int = -1) -> bool:
	var from := _on_road(a, hint_a)
	var to := _on_road(b, hint_b)
	points = PackedVector2Array([a])
	var found := false
	if from.x >= 0 and to.x >= 0:
		found = _search(from, to)
	points.append(b)
	left.resize(points.size())
	left[points.size() - 1] = 0.0
	for k in range(points.size() - 2, -1, -1):
		left[k] = left[k + 1] + points[k].distance_to(points[k + 1])
	i = 0
	return found

## [road, point on it] closest to p.
func _on_road(p: Vector2, hint: int) -> Vector2i:
	var best := Vector2i(-1, 0)
	var near := INF
	for l in _lines.size() if hint < 0 or hint >= _lines.size() else [hint]:
		for k in _lines[l].size():
			var d := _lines[l][k].distance_squared_to(p)
			if d < near:
				near = d
				best = Vector2i(l, k)
	if near > 900.0 and hint >= 0: # the hint was wrong
		return _on_road(p, -1)
	return best

func _along(road: int, from: int, to: int) -> float:
	var sum := 0.0
	for k in range(mini(from, to), maxi(from, to)):
		sum += _lines[road][k].distance_to(_lines[road][k + 1])
	return sum * _cost[road] / maxf(_length[road], 0.01)

func _search(from: Vector2i, to: Vector2i) -> bool:
	var n := _nodes.size()
	var far := PackedFloat32Array()
	var by := PackedInt32Array() ## road by which each junction was reached
	var done := PackedByteArray()
	far.resize(n)
	by.resize(n)
	done.resize(n)
	far.fill(INF)
	by.fill(-1)
	var last := _lines[from.x].size() - 1
	far[_ends[from.x].x] = _along(from.x, 0, from.y)
	far[_ends[from.x].y] = minf(far[_ends[from.x].y], _along(from.x, from.y, last))
	while true:
		var at := -1
		for k in n:
			if not done[k] and far[k] < INF and (at < 0 or far[k] < far[at]):
				at = k
		if at < 0:
			break
		done[at] = 1
		for r in _arms[at]:
			var o := _ends[r].y if _ends[r].x == at else _ends[r].x
			if far[at] + _cost[r] < far[o]:
				far[o] = far[at] + _cost[r]
				by[o] = r
	var e := _ends[to.x]
	var end := _lines[to.x].size() - 1
	var via_a := far[e.x] + _along(to.x, 0, to.y)
	var via_b := far[e.y] + _along(to.x, to.y, end)
	var direct := _along(from.x, from.y, to.y) if from.x == to.x else INF
	if direct <= minf(via_a, via_b):
		if direct == INF:
			return false
		_add(from.x, from.y, to.y)
		return true
	# Backwards from the goal to the road the car is on.
	var node := e.x if via_a <= via_b else e.y
	var legs: Array[Vector3i] = [Vector3i(to.x, 0 if via_a <= via_b else end, to.y)]
	while by[node] >= 0:
		var r := by[node]
		var forward := _ends[r].y == node
		legs.push_front(Vector3i(r, 0 if forward else _lines[r].size() - 1, _lines[r].size() - 1 if forward else 0))
		node = _ends[r].x if forward else _ends[r].y
	var start_first := node == _ends[from.x].x and (node != _ends[from.x].y or _along(from.x, 0, from.y) <= _along(from.x, from.y, last))
	_add(from.x, from.y, 0 if start_first else last)
	for l in legs:
		_add(l.x, l.y, l.z)
	return true

func _add(road: int, from: int, to: int) -> void:
	var step := 1 if to >= from else -1
	var k := from
	while true:
		if points[points.size() - 1].distance_squared_to(_lines[road][k]) > 1.0:
			points.append(_lines[road][k])
		if k == to:
			break
		k += step

## Moves on to where the car is now. Returns how far it is from the way, m.
func follow(p: Vector2) -> float:
	var near := INF
	var best := i
	for k in range(maxi(i - 3, 0), mini(i + 25, points.size() - 1)):
		var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, points[k], points[k + 1]))
		if d < near - 0.01:
			near = d
			best = k
	i = best
	return near

## Metres still to drive from p.
func to_go(p: Vector2) -> float:
	var k := mini(i + 1, points.size() - 1)
	return p.distance_to(points[k]) + left[k]

## The point `ahead` metres further on.
func ahead(p: Vector2, metres: float) -> Vector2:
	var want := maxf(to_go(p) - metres, 0.0)
	var k := mini(i + 1, points.size() - 1)
	while k < points.size() - 1 and left[k] > want:
		k += 1
	return points[k]
