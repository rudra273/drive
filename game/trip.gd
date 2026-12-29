extends RefCounted
## The way to a point the player has set on the map. It stands in for a journey in the HUD, so it has the same fields (game/journey.gd).

const Route := preload("res://game/route.gd")
const RoadMap := preload("res://ui/road_map.gd")
const UI := preload("res://ui/apex_ui.gd")

const COLOR := Color("4cc2ff") ## not the colour of a race route
const REACH := 20.0
## A point this close to a place takes its name, m.
const NAMED := 70.0
const ASTRAY := 45.0
const ASTRAY_TIME := 1.5

var changed := 0
var title := "Your point"
var line := "Follow the arrow"
var distance := -1.0
var aim := Vector3.ZERO
var aim_on := false
var hold := 0.0
var way: ArrayMesh
var spot := Vector2.ZERO
var spot_on := true
var spot_3d := Vector3.ZERO
var over := false
## The journey going on meanwhile, or null: its second plate stays.
var journey: RefCounted

var _route := Route.new()
var _open := false
var _lost := 0.0
var _tick := 0

## p: anywhere on the map; the point is put on the nearest road. car: where it is now. rough: see route.gd.
func setup(world: Node3D, lines: Array[PackedVector2Array], places: Array[Dictionary], p: Vector2, car: Vector3, rough: float) -> void:
	_open = world.has_method("nearest_road")
	var at := Vector3(p.x, 0.0, p.y)
	if _open:
		at.y = world.terrain_height(at)
		at = world.nearest_road(at).get("pos", at)
	else:
		at = world.respawn_transform(world.track_position(at).s).origin
	spot_3d = at
	spot = Vector2(at.x, at.z)
	var near := NAMED
	for q in places:
		var d := spot.distance_to(Vector2(q.transform.origin.x, q.transform.origin.z))
		if d < near:
			near = d
			title = q.name
	_route.setup(lines, world, rough)
	_plan(Vector2(car.x, car.z), -1)
	distance = _route.to_go(Vector2(car.x, car.z))

func _plan(from: Vector2, edge: int) -> void:
	_lost = 0.0
	_route.plan(from, spot, edge)
	var lines: Array[PackedVector2Array] = [_route.points]
	way = RoadMap.build(lines, COLOR, UI.INK)
	changed += 1

## Put somewhere else by a reset or by quick travel.
func moved() -> void:
	_lost = ASTRAY_TIME
	_tick = 0

func step(p: Vector3, speed: float, road: Dictionary, dt: float) -> void:
	_tick -= 1
	if _tick > 0:
		return
	_tick = 12
	var q := Vector2(p.x, p.z)
	if q.distance_to(spot) < REACH and absf(p.y - spot_3d.y) < 12.0:
		over = true
		return
	var off := _route.follow(q)
	# Beside the road the old way stays: it leads back to it.
	_lost = _lost + dt * 12.0 if off > ASTRAY and (not _open or float(road.get("dist", 0.0)) < 12.0) else (_lost if _lost >= ASTRAY_TIME else 0.0)
	if _lost >= ASTRAY_TIME:
		_plan(q, int(road.get("edge", -1)) if _open else -1)
	distance = _route.to_go(q)
	var a := _route.ahead(q, clampf(speed * 2.5, 35.0, 110.0))
	aim = Vector3(a.x, p.y, a.y)
	aim_on = true

func status() -> String:
	return journey.status() if journey else ""
