extends RefCounted
## One rival: decides and drives in road coordinates (metres along the route, metres right of its middle), which is cheap and can never
## leave the road. step() moves it once per physics tick, think() looks around a few times a second, pose() stands the model on the ground
## found by feel(), once per drawn frame.

const Line := preload("res://game/race_line.gd")
const HUB := 0.46
const AXLE := 1.40
const TRACK := 0.94
## Half length and half width, and mass, of the shared rival model.
const HALF_L := 2.45
const HALF_W := 1.13
const MASS := 1100.0
## The middle of a rival stays this far inside the edge of the road, m: one wheel may use the shoulder when passing.
const EDGE := 0.7
const REACH := 75.0 ## how far ahead others matter, m
const GAP := 0.55 ## air left beside another car, m
## Wheels front left, front right, rear left, rear right.
const WX: Array[float] = [-TRACK, TRACK, -TRACK, TRACK]
const WZ: Array[float] = [-AXLE, -AXLE, AXLE, AXLE]

var line: Line
var body: Node3D ## null for the player's stand-in
var hub_r := HUB
var id := 0
var name := ""
# --- place
var s := 0.0 ## along the route, 0..length
var prog := 0.0 ## m since the starting line, negative on the grid
var lat := 0.0
var v := 0.0
var vl := 0.0 ## sideways, m/s
var half_l := HALF_L
var half_w := HALF_W
var mass := MASS
# --- character
var skill := 1.0 ## share of the quickest speed
var temper := 0.5 ## 0 patient .. 1 pushy
var react := 0.2 ## s from the lights to the throttle
var top := 50.0
var acc := 6.0
var brake := 7.0
# --- result
var finished := false
var time := 0.0
# --- state
var going := false
var pace := 1.0
var wait := 0.0
var stuck := 0.0
var slip_t := 0.0 ## a mistake or a knock is still being sorted out
var surface := 0
var near := true ## close enough for the soft shadow under it to be seen
var ground := PackedFloat32Array([0, 0, 0, 0]) ## real ground above the ideal road at each wheel
var spin := 0.0
var yaw := 0.0 ## heading against the road, + right
var knock := 0.0 ## heading left over from a hit, and its rate
var knock_v := 0.0
var braking := false

var _cap := INF
var _hold := NAN ## lateral place wanted while passing or beside others; NAN = the line
var _bias := 0.0 ## m beside the line
var _wide := 0.0 ## sideways drift of a mistake
var _side := 0.0 ## chosen way past, kept for a while
var _lo := -9.0
var _hi := 9.0
var _slip_in := 20.0
var _grid := NAN
var _s0 := 0.0
var _lat0 := 0.0
var _ax := 0.0
var _ay := 0.0
var _wheel := 0
var _y := 0.0 ## body over its wheels, and its speed
var _yv := 0.0
var _last_y := NAN
var _pitch := 0.0
var _roll := 0.0
var _steer := 0.0


func put(at: float, side: float, speed: float) -> void:
	s = fposmod(at, line.length)
	lat = side
	v = speed
	vl = 0.0
	_s0 = s
	_lat0 = lat
	_bias = lat - _off(s)
	_hold = NAN
	_cap = INF
	yaw = 0.0
	knock = 0.0
	knock_v = 0.0
	stuck = 0.0
	_last_y = NAN
	ground.fill(0.0)


## Stays in its box on the grid until it is up to speed.
func on_grid() -> void:
	_grid = lat


func _off(at: float) -> float:
	var f := at / line.step
	var i := int(f) % line.n
	return lerpf(line.off[i], line.off[(i + 1) % line.n], f - floorf(f))


func edge_at(i: int) -> float:
	return maxf(minf(line.half[i] - EDGE, line.room[i]), 0.3)


## One physics tick.
func step(dt: float) -> void:
	_s0 = s
	_lat0 = lat
	if not going:
		return
	if wait > 0.0:
		wait -= dt
		return
	var i := int(s / line.step) % line.n
	var want := minf(line.speed[i] * pace, _cap)
	if slip_t > 0.0:
		slip_t -= dt
		want *= 0.88
	else:
		_wide = move_toward(_wide, 0.0, dt * 1.5)
	var a := 0.0
	if v < want:
		a = minf((want - v) * 5.0, Line.push(acc, v, top) + 0.05)
	else:
		a = maxf((want - v) * 5.0, -brake)
	v = maxf(v + a * dt, 0.0)
	braking = a < -1.5
	_ax = lerpf(_ax, a, minf(dt * 8.0, 1.0))
	_ay = lerpf(_ay, v * v * line.curve[i], minf(dt * 7.0, 1.0))
	# Sideways: a steady hand that pulls towards the wanted place, no quicker than the tyres and the speed allow.
	var f := s / line.step
	var line_now := lerpf(line.off[i], line.off[(i + 1) % line.n], f - floorf(f))
	var goal := (_hold - line_now) if _hold == _hold else _wide
	var pull := clampf((goal - _bias) * 3.2 - vl * 3.2, -5.5, 5.5)
	vl += pull * dt
	var most := 0.4 + v * 0.16
	if absf(vl) > most:
		vl = move_toward(vl, signf(vl) * most, 12.0 * dt)
	if v < 0.5 and stuck < 0.1:
		vl = 0.0
	_bias += vl * dt
	var go := v * dt / maxf(1.0 - lat * line.bend[i], 0.4)
	s += go
	prog += go
	if s >= line.length:
		s -= line.length
	var next := _off(s) + _bias
	var lim := line.room[i]
	if absf(next) > lim:
		next = clampf(next, -lim, lim)
		_bias = next - _off(s)
		if vl * next > 0.0:
			vl = 0.0
	lat = next
	var aim := atan2(lat - _lat0, maxf(go, 0.02)) if v > 1.0 else 0.0
	yaw = lerpf(yaw, clampf(aim, -0.5, 0.5) + _ay * 0.006, minf(dt * 9.0, 1.0))
	if knock != 0.0 or knock_v != 0.0:
		knock_v += (-knock * 30.0 - knock_v * 8.0) * dt
		knock += knock_v * dt
		if absf(knock) + absf(knock_v) < 0.004:
			knock = 0.0
			knock_v = 0.0
	stuck = stuck + dt if v < 2.5 else 0.0
	spin = fmod(spin + v / HUB * dt, TAU)


## A push from the player: change of speed along the road and across it, m/s.
func shove(along: float, across: float, turn: float) -> void:
	v = maxf(v + along, 0.0)
	vl += across
	knock_v += clampf(turn, -2.5, 2.5)
	if absf(along) + absf(across) > 2.5:
		slip_t = maxf(slip_t, 0.6)


func move_side(d: float) -> float:
	var lim := line.room[int(s / line.step) % line.n]
	var before := lat
	lat = clampf(lat + d, -lim, lim)
	_bias += lat - before
	return lat - before


func move_along(d: float) -> void:
	s = fposmod(s + d, line.length)
	prog += d


## Looks around: who is ahead, who is beside, which way past. `everyone` holds the player as well.
func think(everyone: Array, dt: float, ahead_of_player: float, catch_up: float) -> void:
	var i := int(s / line.step) % line.n
	# Quietly easier to catch when far ahead and a little keener when far behind. Nobody notices a few per cent.
	var help := clampf(-(absf(ahead_of_player) - 35.0) / 260.0, -1.0, 0.0) * signf(ahead_of_player) * catch_up
	pace = lerpf(pace, skill * (1.0 + help) * (0.8 if finished else 1.0), minf(dt * 0.8, 1.0))
	if _grid == _grid and prog > 25.0 - id * 3.0:
		_grid = NAN
	_slip_in -= dt
	if _slip_in <= 0.0:
		_slip_in = randf_range(16.0, 45.0) * (1.4 - temper * 0.7)
		if v > 14.0 and absf(line.curve[(i + 8) % line.n]) > 0.004:
			# Too fast into the bend: it runs wide and scrubs off speed.
			slip_t = randf_range(0.8, 1.7)
			_wide = -signf(line.curve[(i + 8) % line.n]) * randf_range(0.6, 1.4)
	var edge := edge_at(i)
	_lo = -edge
	_hi = edge
	_cap = INF
	var path := clampf(_off(fposmod(s + v * 0.35, line.length)) + _wide, -edge, edge)
	if _grid == _grid:
		path = _grid
	var plain := path
	var blocker: RefCounted = null
	var block_gap := INF
	for o: RefCounted in everyone:
		if o == self:
			continue
		var gap: float = o.s - s
		if gap > line.length * 0.5:
			gap -= line.length
		elif gap < -line.length * 0.5:
			gap += line.length
		var reach: float = half_l + o.half_l
		if gap < -reach - 2.0 or gap > REACH:
			continue
		var room: float = half_w + o.half_w + GAP
		if gap < reach + 0.8:
			# Beside it: do not close the door.
			if gap < reach * 0.8 or absf(o.lat - lat) > room - GAP:
				if o.lat > lat:
					_hi = minf(_hi, o.lat - room)
				else:
					_lo = maxf(_lo, o.lat + room)
				continue
		var clear := gap - reach
		var closing: float = v - o.v
		if clear > 5.0 + v * 0.12 + maxf(closing, 0.0) * 2.4:
			continue
		if clear < block_gap and (absf(o.lat - path) < room or absf(o.lat - lat) < room):
			blocker = o
			block_gap = clear
	if blocker == null:
		_side = 0.0
	else:
		path = _pass(blocker, block_gap, path)
	if _lo > _hi:
		var mid := (_lo + _hi) * 0.5
		_lo = mid
		_hi = mid
	path = clampf(path, _lo, _hi)
	# With the road to itself it follows the line exactly; otherwise it steers for a place across the road.
	_hold = NAN if blocker == null and path == plain and _grid != _grid else path


func _pass(o: RefCounted, clear: float, path: float) -> float:
	var room: float = half_w + o.half_w + GAP
	var edge := edge_at(int(o.s / line.step) % line.n) + (0.45 if stuck > 1.5 else 0.0)
	var right: float = o.lat + room
	var left: float = o.lat - room
	var cost_r := absf(right - lat) - _side * 1.5 + (50.0 if right > minf(edge, _hi) else 0.0)
	var cost_l := absf(left - lat) + _side * 1.5 + (50.0 if left < maxf(-edge, _lo) else 0.0)
	var ok := minf(cost_r, cost_l) < 40.0
	var out := path
	# Passing takes a little advantage in speed, less for the pushy ones.
	if ok and (v > o.v - 0.5 - temper or line.speed[int(s / line.step) % line.n] * pace > o.v + 2.0 - temper * 1.5):
		_side = 1.0 if cost_r < cost_l else -1.0
		out = right if _side > 0.0 else left
	else:
		_side = 0.0
	if absf(o.lat - lat) < room - GAP * 0.6:
		# Not clear of it yet: close up, but do not run into it.
		_cap = maxf(o.v + (clear - (1.2 if _side != 0.0 else 2.5)) * 0.9, 1.5 if _side != 0.0 and clear > 0.4 else 0.0)
	return out


## Asks the ground under one wheel per tick; the ray belongs to the race and is shared.
func feel(ray: RayCast3D) -> void:
	_wheel = (_wheel + 1) & 3
	var k := _wheel
	var x := line.place(s - WZ[k], lat + WX[k])
	ray.position = x.origin + Vector3.UP * 1.3
	ray.force_raycast_update()
	if ray.is_colliding():
		var kind := int(ray.get_collider().get_meta(&"surface", 0))
		if kind == 5:
			return # the top of a wall beside the road
		surface = kind
		var h := ray.get_collision_point().y - x.origin.y
		ground[k] = lerpf(ground[k], h, 0.6) if absf(h - ground[k]) < 0.25 else h


## All four wheels at once, after a jump.
func settle(ray: RayCast3D) -> void:
	for q in 8:
		feel(ray)


## Where it is between two ticks: a point on the ground and its frame. Used for drawing.
func pose(k: float, dt: float) -> void:
	var ds := s - _s0
	if ds < -line.length * 0.5:
		ds += line.length
	var at := _s0 + ds * k
	var l := lerpf(_lat0, lat, k)
	var x := line.place(at, l)
	var h := yaw + knock
	var b := x.basis.rotated(x.basis.y, -h) if absf(h) > 0.0005 else x.basis
	# The ground: height, tilt fore and aft, tilt sideways, twist.
	var mid := (ground[0] + ground[1] + ground[2] + ground[3]) * 0.25
	var fore := (ground[0] + ground[1] - ground[2] - ground[3]) / (4.0 * AXLE)
	var over := (ground[1] + ground[3] - ground[0] - ground[2]) / (4.0 * TRACK)
	var twist := (ground[0] - ground[1] - ground[2] + ground[3]) * 0.25
	b = b.rotated(b.x, fore).rotated(b.z, over)
	var y := x.origin.y + mid
	# The body rides over it on its springs.
	if _last_y != _last_y or absf(y - _last_y) > 3.0 or dt <= 0.0:
		_y = 0.0
		_yv = 0.0
	elif going:
		var n := clampf(dt, 0.001, 0.05)
		var rate := clampf((y - _last_y) / n, -14.0, 14.0)
		_climb = lerpf(_climb, rate, minf(n * 6.0, 1.0))
		_yv += ((_climb - rate) * 1.2 - _y * 90.0 - _yv * 11.0) * n
		_y = clampf(_y + _yv * n, -0.10, 0.10)
	_last_y = y
	var q := minf(dt * 7.0, 1.0)
	_pitch = lerpf(_pitch, clampf(_ax * 0.006, -0.05, 0.04), q)
	_roll = lerpf(_roll, clampf(_ay * 0.0085, -0.085, 0.085), q)
	_steer = lerpf(_steer, clampf(line.curve[int(s / line.step) % line.n] * 2.8 + vl * 0.02 - knock * 0.5, -0.5, 0.5), q)
	var tilt := b.rotated(b.x, _pitch).rotated(b.z, _roll)
	body.global_transform = Transform3D(tilt, Vector3(x.origin.x, y + _y, x.origin.z))
	# Wheels stay on the ground while the body moves over them.
	var f := _pitch * AXLE
	var r := _roll * TRACK
	body.pose(dt, v, _steer, spin, Vector4(_hub(-f + r + twist), _hub(-f - r - twist), _hub(f + r - twist), _hub(f - r + twist)), near)


var _climb := 0.0


func _hub(d: float) -> float:
	return hub_r + clampf(d - _y, -0.17, 0.17)
