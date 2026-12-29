extends MultiMeshInstance3D
## The people of a bus journey: they wait beside the road at the next stop, walk to the open door and get on; others get off and walk away.
## Only to look at: what counts is decided in game/journey.gd. All of them are one draw.

const Light := preload("res://game/traffic/world_light.gd")
const MODELS := "res://game/traffic/traffic.res"
const MOST := 30
const SHOWN := 260.0 ## m from which a stop has people
const DOOR := Vector3(1.75, 0.0, -3.9) ## in front of the bus's door, in its own space
const STRIDE := 4.6 ## rad of a step per metre

enum Do { WAIT, BOARD, OUT, STROLL, GONE }

class Person:
	var look := 0
	var doing := Do.WAIT
	var home := Vector3.ZERO ## where they wait
	var pos := Vector3.ZERO
	var to := Vector3.ZERO
	var face := Vector3.FORWARD
	var delay := 0.0
	var speed := 1.4
	var step := 0.0
	var walk := 0.0
	var new := false ## came out of the bus

var people: Array[Person] = []

var _journey: RefCounted
var _world: Node3D
var _car: Node3D
var _seen := -1 ## the goal they stand for
var _open := false
var _side := Vector3.RIGHT ## away from the road at this stop
var _along := Vector3.FORWARD
var _grounded := false
var _mat := ShaderMaterial.new()
var _ray := PhysicsRayQueryParameters3D.new()

func _init() -> void:
	name = "Passengers"
	_mat.shader = load("res://game/traffic/person.gdshader")
	material_override = _mat
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	custom_aabb = AABB(Vector3(-60, -30, -60), Vector3(120, 60, 120))
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = (load(MODELS) as OpenWorldData).d.person
	multimesh.instance_count = MOST
	multimesh.visible_instance_count = 0
	_ray.collision_mask = 1
	hide()

func begin(j: RefCounted, car: Node3D) -> void:
	_journey = j
	_car = car
	_seen = -1
	_open = false
	people.clear()
	j.doors.connect(_doors)

func enter(world: Node3D) -> void:
	_world = world
	_seen = -1
	people.clear()
	suit()

func suit() -> void:
	if _world:
		Light.suit(_world, [_mat])

func end() -> void:
	_journey = null
	people.clear()
	hide()

func set_quality(tier: int) -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tier > 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _process(dt: float) -> void:
	if _journey == null or _world == null:
		return
	var j := _journey
	var near: bool = j.here and j.spot_on and _car.global_position.distance_to(j.spot_3d) < SHOWN
	if near and _seen != j.at:
		_line_up()
	elif _seen != j.at and not people.is_empty() and _car.global_position.distance_to(global_position) > 110.0:
		people.clear()
	visible = not people.is_empty()
	if not visible:
		return
	if not _grounded and _car.global_position.distance_to(global_position) < 70.0:
		_stand()
	for p in people:
		_move(p, dt)
	_draw_all()

## The next stop: as many as will get on, in a loose row on the right, where the bus comes to stand.
func _line_up() -> void:
	var j := _journey
	_seen = j.at
	_grounded = false
	people = people.filter(func(p: Person) -> bool: return p.new and p.pos.distance_to(j.spot_3d) < 60.0)
	var road: Dictionary = _world.nearest_road(j.spot_3d)
	_along = j.arrival()
	var from: Vector3 = j.spot_3d
	var edge := 2.6
	if not road.is_empty() and float(road.dist) < float(road.width) * 0.5 + 2.0:
		var d: Vector3 = road.dir
		_along = Vector3(d.x, 0, d.z).normalized() * (1.0 if d.dot(_along) >= 0.0 else -1.0)
		from = road.pos
		edge = float(road.width) * 0.5 + 0.9
	_side = Vector3(-_along.z, 0, _along.x)
	global_position = from
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(j.def.id) + j.at * 77
	for i in mini((j.exchange() as Vector2i).y, MOST - 12):
		var p := Person.new()
		p.look = rng.randi_range(0, 39)
		p.home = from + _side * (edge + rng.randf_range(0.0, 0.5) + 0.75 * (i % 2)) + _along * (4.5 - 0.62 * i + rng.randf_range(-0.15, 0.15))
		p.home.y = _world.terrain_height(p.home)
		p.pos = p.home
		p.face = (-_side + _along * rng.randf_range(-0.9, 0.5)).normalized()
		p.step = rng.randf() * TAU
		people.append(p)

## Feet on what is really there: pavements are not in the height map, and the solid ground is only there close by.
func _stand() -> void:
	_grounded = true
	for p in people:
		if not p.new:
			p.home.y = _ground(p.home)
			p.pos.y = p.home.y

func _ground(at: Vector3) -> float:
	_ray.from = at + Vector3.UP * 3.0
	_ray.to = at + Vector3.DOWN * 6.0
	var hit := _car.get_world_3d().direct_space_state.intersect_ray(_ray)
	return (hit.position as Vector3).y if not hit.is_empty() else _world.terrain_height(at)

func _door() -> Vector3:
	var at := _car.global_transform * DOOR
	at.y = _ground(at)
	return at

func _doors(open: bool) -> void:
	_open = open
	if not open:
		if _seen == _journey.at: # too soon: the journey only counts on afterwards when the stop was served, see _late()
			_late.call_deferred()
		return
	var n: Vector2i = _journey.exchange()
	var stay: float = _journey.STAY.bus
	var door := _door()
	var outs := mini(n.x, 12)
	if not people.any(func(p: Person) -> bool: return p.new and p.doing != Do.GONE and p.pos.distance_to(door) < 30.0):
		for i in outs:
			if people.size() >= MOST:
				break
			var p := Person.new()
			p.new = true
			p.look = randi_range(0, 39)
			p.doing = Do.OUT
			p.delay = 0.5 + i * minf(0.45, (stay - 1.5) / outs)
			p.pos = door
			var back := -1.0 if i % 3 else 1.0
			p.to = door + _side * randf_range(1.6, 3.0) + _along * back * randf_range(5.0, 14.0)
			p.to.y = _ground(p.to)
			p.speed = randf_range(1.2, 1.6)
			people.append(p)
	var on := people.filter(func(p: Person) -> bool: return not p.new)
	on.sort_custom(func(a: Person, b: Person) -> bool: return a.pos.distance_squared_to(door) < b.pos.distance_squared_to(door))
	for i in on.size():
		var p: Person = on[i]
		p.doing = Do.BOARD
		p.to = door
		p.delay = 0.7 + i * minf(0.4, (stay - 3.2) / on.size())
		p.speed = clampf(p.pos.distance_to(door) / maxf(stay - 0.5 - p.delay, 0.5), 1.4, 4.5)

func _late() -> void:
	if _journey == null or _seen != _journey.at or _journey.over:
		if _journey != null: # served: whoever had not quite reached the door is in
			people = people.filter(func(p: Person) -> bool: return p.new)
		return
	for p in people:
		if not p.new:
			if p.doing == Do.GONE:
				p.pos = p.home
			p.doing = Do.STROLL
			p.to = p.home
			p.speed = 1.5

func _move(p: Person, dt: float) -> void:
	if p.doing == Do.GONE:
		return
	if p.doing == Do.WAIT:
		p.walk = move_toward(p.walk, 0.0, dt * 4.0)
		if _car.global_position.distance_to(p.pos) < 30.0 and not p.new: # they look out for the bus
			var see := _car.global_position - p.pos
			see.y = 0.0
			p.face = p.face.slerp(see.normalized(), minf(dt * 2.0, 1.0)).normalized() if p.face.dot(see.normalized()) > -0.95 else p.face
		return
	if p.delay > 0.0:
		p.delay -= dt
		p.walk = 0.0
		return
	var way := p.to - p.pos
	var left := Vector2(way.x, way.z).length()
	if left < 0.12:
		p.doing = Do.GONE if p.doing == Do.BOARD else Do.WAIT
		return
	var go := minf(p.speed * dt, left)
	p.pos += way * (go / left)
	p.step = fmod(p.step + go * STRIDE, TAU)
	p.walk = move_toward(p.walk, clampf(0.65 + p.speed * 0.2, 0.0, 1.3), dt * 5.0)
	var f := Vector3(way.x, 0, way.z) / left
	p.face = p.face.lerp(f, minf(dt * 9.0, 1.0))
	p.face = p.face.normalized() if p.face.length_squared() > 0.01 else f

func _draw_all() -> void:
	var n := 0
	for p in people:
		if p.doing == Do.GONE or (p.doing == Do.OUT and p.delay > 0.0) or n >= MOST:
			continue
		var tall := 0.93 + 0.013 * (p.look % 10)
		multimesh.set_instance_transform(n, Transform3D(Basis.looking_at(p.face) * tall, p.pos - global_position))
		multimesh.set_instance_custom_data(n, Color(p.step, p.walk, p.look, 0.0))
		n += 1
	multimesh.visible_instance_count = n
