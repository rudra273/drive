extends RefCounted
## Water under the vehicle's wheels: how deep, how wet, how much it holds back, and when it is too deep to go on.
## All it needs of a world is water_height(p) -> float: height of the surface at p, or -INF where there is none. A world without that
## function has no water, and then nothing here does anything. What it looks like: game/water_fx.gd. Rivals drive as if it were dry.

## Less than this is a damp road, m.
const WADE := 0.015
## Water over the ground under the vehicle that ends the drive after DEEP_TIME seconds, m.
const DEEP := 0.60
const DEEP_TIME := 0.6
## A wheel is dry again after this many metres.
const DRY_AFTER := 55.0
## Drag at 0.25 m on all wheels, as deceleration: per m/s and per (m/s)^2, and at most.
const DRAG := Vector3(0.05, 0.0075, 6.0)
## Share of the dirt that comes off per second with all wheels in, standing and at speed.
const WASH := Vector2(0.03, 0.75)

## Per wheel: metres of water over the contact point, height of the surface, and 0..1 how wet the tyre is.
var depth := PackedFloat32Array()
var level := PackedFloat32Array()
var wet := PackedFloat32Array()
## Share of the wheels in water, counting how deep they are, 0..1.
var share := 0.0
## Splashes into the water so far, and how hard the last one was, 0..1.
var plunges := 0
var plunge := 0.0
## True once the vehicle has stood or driven in deep water for a moment.
var too_deep := false

var _world: Node3D
var _tunnels := false
var _next := 0
var _deep_t := 0.0
var _since := 1.0 ## s since the last splash: both front wheels make one

func set_world(w: Node3D) -> void:
	_world = w if w != null and w.has_method("water_height") else null
	_tunnels = _world != null and _world.has_method("in_tunnel")
	clear()

func set_wheels(n: int) -> void:
	depth.resize(n)
	level.resize(n)
	wet.resize(n)
	clear()

func clear() -> void:
	depth.fill(0.0)
	level.fill(-INF)
	wet.fill(0.0)
	share = 0.0
	too_deep = false
	_deep_t = 0.0

## Once per physics tick while driving. One look into the world per tick: each wheel gets its turn, then the middle of the vehicle.
func step(car: RigidBody3D, dt: float) -> void:
	if _world == null:
		return
	var n := depth.size()
	_next = (_next + 1) % (n + 1)
	if _next < n:
		var w: RefCounted = car.wheels[_next]
		level[_next] = _surface(w.contact if w.grounded else car.global_transform * (w.hub_local as Vector3))
	else:
		var p := car.global_position
		var over := _surface(p) - p.y
		_deep_t = _deep_t + dt * (n + 1) if over > DEEP else 0.0
		too_deep = _deep_t > DEEP_TIME
	var speed: float = absf(car.speed)
	var sum := 0.0
	_since += dt
	for i in n:
		var w: RefCounted = car.wheels[i]
		var d := clampf(level[i] - (w.contact as Vector3).y, 0.0, 1.0) if w.grounded else 0.0
		if d > WADE:
			if depth[i] <= WADE and wet[i] < 0.9 and speed > 2.0 and _since > 0.5:
				_since = 0.0
				plunge = clampf(speed / 20.0, 0.1, 1.0)
				plunges += 1
			wet[i] = 1.0
			sum += clampf(d / 0.25, 0.15, 1.6)
		elif wet[i] > 0.0:
			wet[i] = maxf(0.0, wet[i] - (speed * dt) / DRY_AFTER)
		depth[i] = d
	share = minf(sum / n, 1.0)
	if sum > 0.0 and speed > 0.4:
		var v := car.linear_velocity
		v.y = 0.0
		var s := v.length()
		# Weight carries a heavy vehicle through.
		var a := minf(DRAG.x * s + DRAG.y * s * s, DRAG.z) * sum / n * clampf(1500.0 / car.mass, 0.4, 1.0)
		car.apply_central_force(v / maxf(s, 0.01) * (-a * car.mass))

## Dirt washed off in this tick.
func washed(car: RigidBody3D, dt: float) -> float:
	return share * lerpf(WASH.x, WASH.y, clampf(absf(car.speed) / 14.0, 0.0, 1.0)) * dt

func _surface(p: Vector3) -> float:
	var h: float = _world.water_height(p)
	# A road tunnel may pass under a lake.
	return -INF if h - p.y > DEEP and _tunnels and _world.in_tunnel(p) else h
