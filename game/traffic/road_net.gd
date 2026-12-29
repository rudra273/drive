extends RefCounted
## The roads of an open world as lanes to drive on: right-hand traffic, junctions with curves between the lanes, which of them have traffic
## lights. Made once per world from the baked road network. A way is given as (edge, dir, lane): dir 1 drives with the edge's points, -1 against.

const WIDE := 3.0 ## m, half width of a road for vans, trucks and buses
const SMALL := 2.25 ## the same for cars and bikes
const STEPS := 9 ## points of a curve through a junction
const GRIP := 2.6 ## m/s² sideways in bends

var edges: Array = []
var use := PackedByteArray()
var wide := PackedByteArray() ## those of them for the big ones
var exits_of := {} ## node -> [[edge, dir], ...] that leave it
var lights := {} ## nodes with traffic lights
var starts := PackedVector3Array() ## places to begin at, every 25 m
var start_edge := PackedInt32Array()
var start_d := PackedFloat32Array()

var _bend := {} ## edge -> speed limits every 8 m

func setup(world: Node3D) -> void:
	edges = world._edges
	wide = _rings(world, WIDE)
	use = _rings(world, SMALL)
	for i in edges.size():
		if use[i]:
			var d := float(edges[i].cut0) + 4.0
			while d < float(edges[i].L) - float(edges[i].cut1) - 12.0:
				starts.append(lane(i, 1, 0, d))
				start_edge.append(i)
				start_d.append(d)
				d += 25.0
	_find_lights(world)

## The roads at least this wide that lead somewhere: nobody turns round here, so roads that end stay empty.
func _rings(world: Node3D, least: float) -> PackedByteArray:
	var o := PackedByteArray()
	o.resize(edges.size())
	for i in edges.size():
		var e: Dictionary = edges[i]
		o[i] = 1 if float(e.hw) >= least and int(e.surface) == 0 and float(e.L) > float(e.cut0) + float(e.cut1) + 14.0 and e.a != e.b else 0
	for x: Dictionary in world.exits():
		o[int(x.edge)] = 0
	while true:
		exits_of.clear()
		for i in edges.size():
			if o[i]:
				for q: Array in [[edges[i].a, 1], [edges[i].b, -1]]:
					if not exits_of.has(q[0]):
						exits_of[q[0]] = []
					exits_of[q[0]].append([i, q[1]])
		var again := false
		for i in edges.size():
			if o[i] and (exits_of[edges[i].a].size() < 2 or exits_of[edges[i].b].size() < 2):
				o[i] = 0
				again = true
		if not again:
			break
	return o

func _find_lights(world: Node3D) -> void:
	for n: Node in world._ext:
		if not "_fi" in n or not "_names" in n:
			continue
		var at := PackedVector2Array()
		for i in n._fi.size():
			if str(n._names[n._fi[i]]).begins_with("traffic_light"):
				at.append(Vector2(n._fx[i * 4], n._fx[i * 4 + 2]))
		for node: String in exits_of:
			var q: Array = exits_of[node][0]
			var e: Dictionary = edges[q[0]]
			var p: Vector3 = e.p[0] if q[1] == 1 else e.p[-1]
			for l in at:
				if l.distance_squared_to(Vector2(p.x, p.z)) < 484.0:
					lights[node] = true
					break

func goes_to(edge: int, dir: int) -> String:
	return edges[edge].b if dir > 0 else edges[edge].a

## Where the lane begins and ends, m from where the road does.
func begin(edge: int, dir: int) -> float:
	return maxf(float(edges[edge].cut0 if dir > 0 else edges[edge].cut1), 3.0)

func end(edge: int, dir: int) -> float:
	return float(edges[edge].L) - maxf(float(edges[edge].cut1 if dir > 0 else edges[edge].cut0), 3.0)

## d m along the way. shift: m to the right of the lane.
func lane(edge: int, dir: int, k: int, d: float, shift := 0.0) -> Vector3:
	var e: Dictionary = edges[edge]
	var p: PackedVector3Array = e.p
	var n := p.size() - 1
	var f := clampf((d if dir > 0 else float(e.L) - d) / float(e.L), 0.0, 1.0) * n
	var i := mini(int(f), n - 1)
	var u := f - i
	var a := p[i]
	var b := p[i + 1]
	var t := b - a
	var l := sqrt(t.x * t.x + t.z * t.z)
	var lat := (float(e.hw) * (2 * k + 1) / (2.0 * float(e.lanes)) + shift) * dir
	return Vector3(a.x + t.x * u - t.z / l * lat, a.y + t.y * u - lat * lerpf(e.bank[i], e.bank[i + 1], u), a.z + t.z * u + t.x / l * lat)

func heading(edge: int, dir: int, d: float) -> Vector3:
	var e: Dictionary = edges[edge]
	var p: PackedVector3Array = e.p
	var n := p.size() - 1
	var i := clampi(int((d if dir > 0 else float(e.L) - d) / float(e.L) * n), 0, n - 1)
	return (p[i + 1] - p[i]).normalized() * dir

## How fast one can be there because of the bends.
func limit(edge: int, dir: int, d: float) -> float:
	if not _bend.has(edge):
		var p: PackedVector3Array = edges[edge].p
		var o := PackedFloat32Array()
		for i in range(0, p.size(), 4):
			var a := p[maxi(i - 5, 0)]
			var c := p[mini(i + 5, p.size() - 1)]
			var m := p[i]
			var t1 := Vector2(m.x - a.x, m.z - a.z)
			var t2 := Vector2(c.x - m.x, c.z - m.z)
			var turn := absf(t1.angle_to(t2)) if t1.length_squared() > 1.0 and t2.length_squared() > 1.0 else 0.0
			o.append(sqrt(GRIP * (t1.length() + t2.length()) * 0.5 / maxf(turn, 0.004)))
		_bend[edge] = o
	var b: PackedFloat32Array = _bend[edge]
	return b[clampi(int((d if dir > 0 else float(edges[edge].L) - d) / 8.0 + 0.5), 0, b.size() - 1)]

## Which way on: [edge, dir, lane, turn to the right in rad]. Left turns from the inner lane, right turns from the outer one.
func onward(edge: int, dir: int, k: int, big: bool) -> Array:
	var here := heading(edge, dir, end(edge, dir))
	var can: Array = []
	var many := int(edges[edge].lanes) > 1
	for q: Array in exits_of[goes_to(edge, dir)]:
		if q[0] == edge or (big and not wide[q[0]]):
			continue
		var there := heading(q[0], q[1], begin(q[0], q[1]))
		var turn := Vector2(here.x, here.z).angle_to(Vector2(there.x, there.z))
		if absf(turn) > 2.5 or (many and ((k == 0 and turn > 0.6) or (k > 0 and turn < -0.6))):
			continue
		var lanes := int(edges[q[0]].lanes)
		var to := mini(k, lanes - 1) if absf(turn) <= 0.6 else (lanes - 1 if turn > 0.0 else 0)
		can.append([q[0], q[1], to, turn])
		if absf(turn) < 0.6: # most go straight on
			can.append(can[-1])
	for any: bool in [false, true]: # rather a sharp turn than none, and for a truck rather a narrow road than none
		if can.is_empty():
			for q: Array in exits_of[goes_to(edge, dir)]:
				if q[0] != edge and (any or not big or wide[q[0]]):
					var there := heading(q[0], q[1], begin(q[0], q[1]))
					can.append([q[0], q[1], 0, Vector2(here.x, here.z).angle_to(Vector2(there.x, there.z))])
	return can.pick_random() if not can.is_empty() else [edge, -dir, 0, PI] # the road ends: back the same way

## Points of the curve through the junction.
func curve(edge: int, dir: int, k: int, to: Array) -> PackedVector3Array:
	var a := lane(edge, dir, k, end(edge, dir))
	var b := lane(to[0], to[1], to[2], begin(to[0], to[1]))
	var ta := heading(edge, dir, end(edge, dir))
	var tb := heading(to[0], to[1], begin(to[0], to[1]))
	var h := a.distance_to(b) * (0.36 + 0.10 * absf(to[3]) / PI)
	var o := PackedVector3Array()
	for i in STEPS + 1:
		o.append(a.bezier_interpolate(a + ta * h, b - tb * h, b, float(i) / STEPS))
	return o
