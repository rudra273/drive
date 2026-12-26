extends RefCounted
## What rivals know about a world's main route: where the road lies, the line they like to drive on it, and how fast it can be taken.
## Worked out once per world from the interface every world has (respawn_transform, track_position); flat arrays, one entry every `step` metres.
## Offsets and curvatures are positive to the right of the driving direction.

const STEP := 3.0
## Kept free between the middle of a car on the line and the edge of the road, m.
const MARGIN := 1.55

var length := 0.0
var step := STEP
var n := 0
var pos := PackedVector3Array() ## middle of the road, on its surface
var dir := PackedVector2Array() ## driving direction on the map (x, z)
var slope := PackedFloat32Array() ## rise of the surface per metre to the right
var half := PackedFloat32Array() ## half the width of the road
var room := PackedFloat32Array() ## how far from the middle the middle of a rival may ever get: near a wall or a rail less
var bend := PackedFloat32Array() ## curvature of the middle of the road
var off := PackedFloat32Array() ## the line, m from the middle
var curve := PackedFloat32Array() ## curvature of the line
var speed := PackedFloat32Array() ## quickest speed at each point with the pace last given to set_pace()
var clock := PackedFloat32Array() ## s from point 0 at that speed; one entry more than the others


func build(world: Node3D) -> void:
	length = world.track_length
	n = int(length / STEP)
	step = length / n
	pos.resize(n)
	dir.resize(n)
	for a: PackedFloat32Array in [slope, half, room, bend, off, curve, speed]:
		a.resize(n)
	clock.resize(n + 1)
	for i in n:
		var x: Transform3D = world.respawn_transform(i * step)
		var at: Dictionary = world.track_position(x.origin, i * step)
		var r := x.basis.x
		var f := -x.basis.z
		pos[i] = x.origin - x.basis.y * 0.05
		dir[i] = Vector2(f.x, f.z).normalized()
		slope[i] = r.y / maxf(Vector2(r.x, r.z).length(), 0.1)
		half[i] = float(at.width) * 0.5
	for i in n:
		bend[i] = dir[posmod(i - 1, n)].angle_to(dir[(i + 1) % n]) / (2.0 * step)
	_find_walls(world.get_world_3d().direct_space_state)
	_find_line()


## Looks to both sides at knee height for walls and rails.
func _find_walls(space: PhysicsDirectSpaceState3D) -> void:
	var q := PhysicsRayQueryParameters3D.new()
	q.collision_mask = 1
	var free := PackedFloat32Array()
	free.resize(n)
	for i in n:
		var least := half[i] - 0.2
		for side: float in [-1.0, 1.0]:
			var out := Vector3(-dir[i].y, slope[i], dir[i].x) * side
			q.from = pos[i] + Vector3.UP * 0.55
			q.to = q.from + out * (half[i] + 1.2)
			var hit := space.intersect_ray(q)
			if hit and int((hit.collider as Object).get_meta(&"surface", 0)) == 5:
				least = minf(least, q.from.distance_to(hit.position) - 1.35)
		free[i] = maxf(least, 0.3)
	for i in n:
		room[i] = minf(free[i], minf(free[posmod(i - 1, n)], free[(i + 1) % n]))


## An elastic band laid round the loop between the edges, tightened first with few points and then with more.
func _find_line() -> void:
	off.fill(0.0)
	for pass_i: Vector2i in [Vector2i(8, 40), Vector2i(4, 14), Vector2i(2, 8)]:
		var hop := pass_i.x
		var m := n / hop
		for q in pass_i.y:
			for k in m:
				var i := k * hop
				var a := ((k + m - 1) % m) * hop
				var b := ((k + 1) % m) * hop
				var side := Vector2(-dir[i].y, dir[i].x)
				var here := _flat(i)
				var mid := (_flat(a) + side_of(a) * off[a] + _flat(b) + side_of(b) * off[b]) * 0.5
				var lim := maxf(minf(half[i] - MARGIN, room[i]), 0.0)
				off[i] = clampf(lerpf(off[i], (mid - here).dot(side), 0.9), -lim, lim)
		for k in m:
			var i := k * hop
			var b := ((k + 1) % m) * hop
			var gap := hop if k < m - 1 else n - i
			for j in range(1, gap):
				off[i + j] = lerpf(off[i], off[b], float(j) / gap)
	# Not quite the shortest way, and without corners.
	var raw := off.duplicate()
	for i in n:
		var s := 0.0
		for j in range(-3, 4):
			s += raw[posmod(i + j, n)]
		off[i] = s / 7.0 * 0.85
	for i in n:
		var a := posmod(i - 3, n)
		var b := (i + 3) % n
		var p := _flat(a) + side_of(a) * off[a]
		var q := _flat(i) + side_of(i) * off[i]
		var r := _flat(b) + side_of(b) * off[b]
		curve[i] = (q - p).angle_to(r - q) / maxf((r - p).length() * 0.5, 0.5)


func _flat(i: int) -> Vector2:
	return Vector2(pos[i].x, pos[i].z)


func side_of(i: int) -> Vector2:
	return Vector2(-dir[i].y, dir[i].x)


## pace: top m/s, grip, brake and acc in m/s2, as in "race" of vehicle/registry.gd.
func set_pace(pace: Dictionary) -> void:
	var top: float = pace.top
	var brake: float = float(pace.brake) * 0.8
	var acc: float = pace.acc
	for i in n:
		speed[i] = minf(top, sqrt(float(pace.grip) / maxf(absf(curve[i]), 0.0001)))
	for i in range(2 * n - 1, -1, -1):
		var v := speed[(i + 1) % n]
		speed[i % n] = minf(speed[i % n], sqrt(v * v + 2.0 * brake * step))
	for i in 2 * n:
		var v := speed[i % n]
		var j := (i + 1) % n
		speed[j] = minf(speed[j], sqrt(v * v + 2.0 * push(acc, v, top) * step))
	clock[0] = 0.0
	for i in n:
		clock[i + 1] = clock[i] + step / speed[i]


static func push(acc: float, v: float, top: float) -> float:
	var x := v / (top * 1.04)
	return acc * maxf(1.0 - x * x, 0.0)


## Seconds for one lap at the pace.
func lap_time() -> float:
	return clock[n]


## Seconds for d metres from s on.
func time_for(s: float, d: float) -> float:
	var a := fposmod(s, length)
	var b := a + maxf(d, 0.0)
	return floorf(b / length) * clock[n] + clock[mini(int(fposmod(b, length) / step), n)] - clock[mini(int(a / step), n)]


## Straightest place for a start within `reach` metres of s: room for the grid before it and a run after it.
func start_near(s: float, reach: float, before: float, after: float) -> float:
	var best := s
	var least := INF
	for k in range(-int(reach / 15.0), int(reach / 15.0) + 1):
		var at := s + k * 15.0
		var worst := 0.0
		for j in range(-int(before / step), int(after / step)):
			worst = maxf(worst, absf(bend[posmod(int(at / step) + j, n)]))
		worst += absf(k) * 0.00002 - half[posmod(int(at / step), n)] * 0.0002
		if worst < least:
			least = worst
			best = at
	return fposmod(best, length)


## On the surface, `lat` metres right of the middle, facing along the road.
func place(s: float, lat: float) -> Transform3D:
	var f := fposmod(s, length) / step
	var i := int(f) % n
	var j := (i + 1) % n
	var u := f - floorf(f)
	var p := pos[i].lerp(pos[j], u)
	var d := dir[i].lerp(dir[j], u).normalized()
	var fw := Vector3(d.x, (pos[j].y - pos[i].y) / step, d.y).normalized()
	var r := Vector3(-d.y, lerpf(slope[i], slope[j], u), d.x).normalized()
	return Transform3D(Basis(r, r.cross(fw), -fw).orthonormalized(), p + Vector3(-d.y, lerpf(slope[i], slope[j], u), d.x) * lat)
