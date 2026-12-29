extends RefCounted
## One journey being driven: which goal is next, the way there, what happens at a goal, and what is kept between sessions.
## The game calls enter() for every world and step() on every tick; HUD and maps read the fields below. The list is in game/journeys.gd.

const Atlas := preload("res://game/atlas.gd")
const Route := preload("res://game/route.gd")
const RoadMap := preload("res://ui/road_map.gd")
const Worlds := preload("res://game/worlds.gd")
const UI := preload("res://ui/apex_ui.gd")

## How close counts as there, and how long to stand, per kind.
const REACH := {"bus": 17.0, "view": 20.0, "pass": 26.0}
const STAY := {"bus": 6.5, "view": 2.5, "pass": 0.0}
const STANDING := 0.7
## Off the way by this much for this long while on another road: look for a new one.
const ASTRAY := 45.0
const ASTRAY_TIME := 1.5
const SEATS := 44
## Push in g that people do not mind, points lost per g above it and second.
const GENTLE := 0.26
const HARSH := 60.0

## A goal has been reached. text: for the player.
signal reached(text: String)
## Doors of the bus: open or closed.
signal doors(open: bool)
signal finished

var def := {}
var at := 0 ## index of the next goal
var time := 0.0
var metres := 0.0
var aboard := 0
var carried := 0
var points := 0
var comfort := 100.0
var over := false

# For the HUD and the maps. `changed` counts up whenever one of the texts or the way is another.
var changed := 0
var title := ""
var line := ""
var distance := -1.0 ## m to the goal or to the tunnel that leads there, -1 = not known
var aim := Vector3.ZERO ## where the arrow points
var aim_on := false
var hold := 0.0 ## 0..1 of the stay at a goal
var way: ArrayMesh ## the way on the map, or null
var spot := Vector2.ZERO ## goal or tunnel on the map
var spot_on := false
var spot_3d := Vector3.ZERO
var here := false ## the goal is in this world

var _world: Node3D
var _world_id := ""
var _map := {}
var _route: Route
var _exit := {}
var _tick := 0
var _lost := 0.0
var _open := false
var _soft := Vector2.ZERO
var _stay := 0.0
var _swallow := 0.0 ## s for which pushes do not count: just put somewhere else

## saved: what save() gave, or {}.
func setup(d: Dictionary, saved: Dictionary) -> void:
	def = d
	var done: Array = saved.get("done", [])
	while at < goals().size() and goals()[at].key in done:
		at += 1
	if at >= goals().size(): # the list has changed since: begin again
		at = 0
		saved = {}
	time = saved.get("time", 0.0)
	metres = saved.get("metres", 0.0)
	aboard = saved.get("aboard", 0)
	carried = saved.get("carried", 0)
	points = saved.get("points", 0)
	comfort = saved.get("comfort", 100.0)

func goals() -> Array[Dictionary]:
	return def.goals

func goal() -> Dictionary:
	return goals()[mini(at, goals().size() - 1)]

## Where to begin or go on: {world, pos, dir}, or without pos: {world, place}.
static func begin(d: Dictionary, saved: Dictionary) -> Dictionary:
	if saved.has("world") and saved.has("pos") and saved.world in Atlas.ids():
		return {"world": saved.world, "pos": saved.pos, "dir": saved.get("dir", Vector3.FORWARD)}
	return d.start

## car: null keeps the place out of it.
func save(car: Node3D) -> Dictionary:
	var done := []
	for k in at:
		done.append(goals()[k].key)
	var o := {"done": done, "time": time, "metres": metres, "aboard": aboard, "carried": carried, "points": points, "comfort": comfort}
	if car and _world:
		var p := car.global_position
		var dir := -car.global_basis.z
		# Not in a tunnel: which side of the line, and is the other world ready? Better in front of it.
		var e := _tunnel_at(p)
		if not e.is_empty():
			p = (e.portal as Transform3D) * Vector3(0, 0, 35.0)
		o.merge({"world": _world_id, "pos": p, "dir": dir})
	return o

## The exit whose tunnel p is in, or {}.
func _tunnel_at(p: Vector3) -> Dictionary:
	if not _world.has_method("exit_distance"):
		return {}
	var i: int = _world.nearest_exit(p)
	if i < 0:
		return {}
	var e: Dictionary = (_world.exits() as Array[Dictionary])[i]
	# The mouth is 270 m before the place from which the outside cannot be seen.
	return e if _world.exit_distance(p) < float(e.dark) + 269.0 else {}

## The last goal behind the car if it is in this world, else this world's own start.
func last_stop(world: Node3D, id: String) -> Transform3D:
	var place := ""
	if at > 0 and goals()[at - 1].world == id:
		place = goals()[at - 1].place
	elif at == 0 and def.start.world == id:
		place = def.start.place
	var t: Transform3D = world.spawn_transform()
	for p: Dictionary in world.places():
		if p.name == place:
			t = p.transform
	if _route == null or not spot_on:
		return t
	# On the road there, looking the way the journey goes on.
	_plan(t.origin, world.nearest_road(t.origin))
	var a := _route.ahead(Vector2(t.origin.x, t.origin.z), 60.0)
	return world.road_transform(t.origin, Vector3(a.x - t.origin.x, 0.0, a.y - t.origin.z))

## The car is in this world from now on. map: Crossing.describe() of it.
func enter(world: Node3D, id: String, map: Dictionary) -> void:
	_world = world
	_world_id = id
	_map = map
	_route = Route.new()
	_route.setup(map.lines, world, 1.0 if "buggy" in def.vehicles else 2.5)
	_soft = Vector2.ZERO
	_target()

## The present world is about to go.
func leave() -> void:
	_world = null
	_route = null
	way = null
	aim_on = false
	spot_on = false
	hold = 0.0
	changed += 1

## Put somewhere else by a reset.
func moved() -> void:
	_swallow = 1.0
	_soft = Vector2.ZERO
	_tick = 0
	if _lost != INF: # else there is no way yet
		_lost = ASTRAY_TIME
	_shut()

func _target() -> void:
	var g := goal()
	here = g.world == _world_id
	_exit = {}
	spot_on = false
	way = null
	hold = 0.0
	_stay = 0.0
	if here:
		title = g.place
		line = "%s %d of %d" % [{"bus": "Stop", "view": "Viewpoint"}.get(def.kind, "Goal"), at + 1, goals().size()]
		for p: Dictionary in _map.places:
			if p.name == g.place:
				spot_3d = (p.transform as Transform3D).origin
				spot_on = true
	else:
		var exit := Atlas.exit_towards(_world_id, g.world)
		title = g.place
		line = "Follow the arrow to the tunnel"
		if not exit.is_empty():
			_exit = _world.exit_by_id(exit)
		if not _exit.is_empty():
			spot_3d = (_exit.portal as Transform3D).origin
			spot_on = true
			title = "Tunnel to %s" % _exit.name
			line = "Then %s%s" % [g.place, "" if g.world == _exit.to else " in " + str(Worlds.find(g.world).get("name", ""))]
		else:
			line = "In %s: no road leads there" % Worlds.find(g.world).get("name", "another world")
	spot = Vector2(spot_3d.x, spot_3d.z)
	_lost = INF # look for the way on the next look
	_tick = 0
	distance = -1.0
	aim_on = false
	changed += 1

func _plan(p: Vector3, road: Dictionary) -> void:
	_lost = 0.0
	_route.plan(Vector2(p.x, p.z), spot, int(road.get("edge", -1)), int(_exit.get("edge", -1)))
	var lines: Array[PackedVector2Array] = [_route.points]
	way = RoadMap.build(lines, UI.ACCENT, UI.INK)
	changed += 1

## road: nearest_road() of the car, a few ticks old at most.
func step(car: RigidBody3D, road: Dictionary, dt: float) -> void:
	if _world == null or over:
		return
	var p := car.global_position
	var speed: float = absf(car.speed)
	time += dt
	metres += speed * dt
	if def.kind == "bus":
		_feel(car, dt)
	_tick -= 1
	if _tick <= 0:
		_tick = 12
		if spot_on:
			_look(p, speed, road, dt * 12.0)
	if here and spot_on:
		_arrive(p, speed, dt)

func _look(p: Vector3, speed: float, road: Dictionary, dt: float) -> void:
	var q := Vector2(p.x, p.z)
	var tunnel := _tunnel_at(p)
	if not tunnel.is_empty() and is_same(tunnel, _exit):
		aim = (_exit.leave as Transform3D).origin
		aim_on = true
		distance = -1.0
		return
	if _lost == INF:
		_plan(p, road)
	var off := _route.follow(q)
	_lost = _lost + dt if off > ASTRAY and float(road.get("dist", 0.0)) < 12.0 else 0.0
	if _lost > ASTRAY_TIME and tunnel.is_empty(): # its bends are not on the map
		_plan(p, road)
	distance = _route.to_go(q)
	var a := _route.ahead(q, clampf(speed * 2.5, 35.0, 110.0))
	aim = Vector3(a.x, p.y, a.y)
	var there := here and q.distance_to(spot) < float(REACH[def.kind])
	if there == aim_on: # at the goal there is nowhere left to point
		changed += 1
	aim_on = not there

func _arrive(p: Vector3, speed: float, dt: float) -> void:
	var near := Vector2(p.x - spot.x, p.z - spot.y).length() < float(REACH[def.kind]) and absf(p.y - spot_3d.y) < 12.0
	var need: float = STAY[def.kind]
	if not near or (need > 0.0 and speed > STANDING):
		if _open:
			_shut()
			reached.emit("Doors shut too soon")
		_stay = 0.0
		hold = 0.0
		return
	if need > 0.0 and not _open and def.kind == "bus":
		_open = true
		doors.emit(true)
	_stay += dt
	hold = clampf(_stay / maxf(need, 0.01), 0.0, 1.0)
	if _stay >= need:
		_done()

func _shut() -> void:
	_stay = 0.0
	hold = 0.0
	if _open:
		_open = false
		doors.emit(false)

## How many get off and on at the present goal, the same whenever it is asked.
func exchange() -> Vector2i:
	if def.kind != "bus":
		return Vector2i.ZERO
	if at >= goals().size() - 1:
		return Vector2i(aboard, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(def.id + goal().key)
	var off := int(aboard * rng.randf_range(0.15, 0.5))
	return Vector2i(off, mini(rng.randi_range(6, 15), SEATS - aboard + off))

## Which way the car will be going when it gets to the goal.
func arrival() -> Vector3:
	if _route and _route.points.size() > 1:
		var end := _route.points[_route.points.size() - 1]
		for k in range(_route.points.size() - 2, -1, -1):
			if end.distance_to(_route.points[k]) > 4.0:
				var d := (end - _route.points[k]).normalized()
				return Vector3(d.x, 0, d.y)
	return Vector3.FORWARD

func _done() -> void:
	_shut()
	var g := goal()
	var last := at == goals().size() - 1
	var text := "%s reached" % g.place
	if def.kind == "bus":
		var n := exchange()
		var off := n.x
		var on := n.y
		var won := int(roundf(comfort * aboard * 0.1))
		points += won
		aboard += on - off
		carried += on
		text = "%d off, %d on" % [off, on]
		if won > 0:
			text += "   +%d comfort" % won
		comfort = 100.0
	elif def.kind == "view":
		text = "%s: seen" % g.place
	at += 1
	if last:
		over = true
		spot_on = false
		aim_on = false
		way = null
		changed += 1
		reached.emit(text)
		finished.emit()
		return
	reached.emit(text)
	_target()

## What people on board feel: the push without the rattle of the road.
func _feel(car: RigidBody3D, dt: float) -> void:
	if _swallow > 0.0:
		_swallow -= dt
		return
	var g: Vector3 = car.accel_g
	_soft = _soft.lerp(Vector2(g.x, g.z), 1.0 - exp(-dt * 6.0))
	var push := _soft.length() - GENTLE
	if push > 0.0 and aboard > 0:
		comfort = maxf(0.0, comfort - minf(push, 1.0) * HARSH * dt)

func bump(strength: float) -> void:
	if def.kind == "bus" and aboard > 0 and _swallow <= 0.0:
		comfort = maxf(0.0, comfort - minf(strength * 4.0, 25.0))

## Second plate of the HUD, "" when there is nothing to say.
func status() -> String:
	return "%d on board   Comfort %d%%" % [aboard, roundi(comfort)] if def.kind == "bus" else ""

## For the results page: [label, value].
func results() -> Array[Array]:
	var km: bool = Settings.values["units_kmh"]
	var o: Array[Array] = [["Time", clock(time)], ["Distance", "%.1f %s" % [metres / (1000.0 if km else 1609.34), "km" if km else "mi"]]]
	match def.kind:
		"bus":
			o.append_array([["Stops served", str(goals().size())], ["Passengers carried", str(carried)], ["Comfort points", str(points)]])
		"view":
			o.append(["Viewpoints", str(goals().size())])
		_:
			o.append(["Goals", str(goals().size())])
	o.append(["Worlds", str(PackedStringArray(def.through).size())])
	return o

static func clock(t: float) -> String:
	var s := int(t)
	return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60] if s >= 3600 else "%d:%02d" % [s / 60, s % 60]
