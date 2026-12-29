extends Node3D
## Other people on the road in Free Roam and on journeys: many in the city, a few elsewhere. They keep to their lanes, stop at red lights and
## behind whoever is in front, give way at junctions and go round what stands in the way. They drive on lines of the road network
## (road_net.gd), not on the physics engine; only the closest have a solid body, and one that is hit is left to the physics.

const Net := preload("res://game/traffic/road_net.gd")
const Light := preload("res://game/traffic/world_light.gd")
const MODELS := "res://game/traffic/traffic.res"

## How many, per graphics level. Worlds that are not listed get REST, [0, 0, 0] keeps a world empty.
const COUNT := {"city": [16, 28, 40], "circuit": [0, 0, 0]}
const REST := [3, 5, 6]
## Hatchback, saloon, van, truck, bus, motorbike: how often.
const MIX_CITY: Array[float] = [0.27, 0.25, 0.12, 0.06, 0.05, 0.25]
const MIX_REST: Array[float] = [0.28, 0.24, 0.12, 0.20, 0.0, 0.16]
const PAINTS: Array[Vector3] = [Vector3(0.52, 0.53, 0.54), Vector3(0.60, 0.60, 0.58), Vector3(0.075, 0.08, 0.09), Vector3(0.46, 0.055, 0.045), Vector3(0.08, 0.15, 0.31), Vector3(0.66, 0.44, 0.08),
	Vector3(0.22, 0.25, 0.24), Vector3(0.62, 0.63, 0.62), Vector3(0.12, 0.19, 0.25), Vector3(0.16, 0.30, 0.33), Vector3(0.36, 0.33, 0.29), Vector3(0.50, 0.20, 0.08)]
const DETAIL := [22.0, 50.0, 85.0] ## m up to which the full models are drawn
const MOST := 40
const BODIES := 8
const SOLID := 42.0
const THINK := 8 ## physics ticks between two looks around
const CYCLE := 24.0 ## s of the traffic lights, as in street.gdshader
const GAP := 2.4
const TIME := 1.1

enum Is { DRIVING, LOOSE, HIT, BACK }

class Ride:
	var id := 0
	var kind := 0
	var paint := 0
	var half := Vector2(2.2, 0.9) ## half length, half width
	var axle := 1.3
	var radius := 0.33
	var mass := 1300.0
	var eager := 1.0
	var pull := 2.2
	# --- where
	var edge := 0
	var dir := 1
	var lane := 0
	var d := 0.0 ## m along the road, or along the curve while turning
	var turning := false
	var next: Array = []
	var curve := PackedVector3Array()
	var curve_l := 0.0
	var was := PackedVector3Array() ## the curve it came through
	var shift := 0.0 ## m beside the lane
	var shift_to := 0.0
	var slide := 0.0 ## m sideways per m forward, for the way it points
	# --- how
	var v := 0.0
	var a := 0.0
	var spin := 0.0
	var steer := 0.0
	var go := false ## the junction ahead is its own
	var node := ""
	var state := Is.DRIVING
	var t := 0.0
	var held := 0.0 ## s it has been standing behind something that does not move
	var body: RigidBody3D
	var from := Transform3D()
	var pos := Vector3.ZERO
	var braking := false

var rides: Array[Ride] = []
var signal_t := 0.0
## Work done in microseconds, for tests.
var cost := 0

var _net: Net
var _world: Node3D
var _id := ""
var _car: RigidBody3D
var _camera: Camera3D
var _models: Array = []
var _near: Array[MultiMeshInstance3D] = []
var _far: MultiMeshInstance3D
var _blob: MultiMeshInstance3D
var _mats: Array[ShaderMaterial] = []
var _bodies: Array[RigidBody3D] = []
var _tier := 1
var _on := false
var _tick := 0
var _made := 0
var _pick := PackedInt32Array()
var _pick_t := 0.0
var _last := Vector3.INF
var _at_node := {} ## node -> rides that may be in the junction
var _full := Vector2(2.2, 0.95)
var _street: ShaderMaterial
var _voices: Array[AudioStreamPlayer3D] = []
var _loops: Array[AudioStream] = []
const RUSH_AT := 0.7 ## s from the start of a passing sound to the moment the car is closest
var _rushes: Array[AudioStream] = []
var _rush := AudioStreamPlayer3D.new()
var _rush_of: Ride
var _rush_wait := {} ## id of a ride -> s until it may be heard passing again

func _init() -> void:
	name = "Traffic"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var d: Dictionary = (load(MODELS) as OpenWorldData).d
	_models = d.models
	for k in 2:
		var m := ShaderMaterial.new()
		m.shader = load("res://game/traffic/traffic.gdshader")
		m.set_shader_parameter(&"paints", PackedVector3Array(PAINTS))
		m.set_shader_parameter(&"far", k == 1)
		_mats.append(m)
	for q: Dictionary in _models:
		_near.append(_many(q.mesh, _mats[0], 14))
	_far = _many(d.far, _mats[1], MOST)
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.55, 1.45) # the soft edge reaches out from under the car
	var cm := ShaderMaterial.new()
	cm.shader = load("res://car/shaders/contact.gdshader")
	cm.set_shader_parameter(&"tex", load("res://buggy/tex_contact.png"))
	cm.render_priority = -1
	_blob = _many(pm, cm, MOST)
	for i in BODIES:
		var b := RigidBody3D.new()
		b.collision_layer = 0
		b.collision_mask = 0
		b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		b.freeze = true
		b.contact_monitor = true
		b.max_contacts_reported = 4
		b.continuous_cd = false
		var pmat := PhysicsMaterial.new()
		pmat.friction = 0.45
		pmat.bounce = 0.05
		b.physics_material_override = pmat
		var c := CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		b.add_child(c)
		b.set_meta(&"free", true)
		_bodies.append(b)
		add_child(b)

func _many(mesh: Mesh, mat: Material, most: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true # without them the engine hands black to the shader
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = most
	mm.visible_instance_count = 0
	for i in most:
		mm.set_instance_color(i, Color.WHITE)
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	n.custom_aabb = AABB(Vector3(-500, -200, -500), Vector3(1000, 400, 1000))
	n.visible = false
	add_child(n)
	return n

## light and heavy: engine loops for the two closest.
## rushes: cars going past.
func set_sounds(light: AudioStream, heavy: AudioStream, rushes: Array[AudioStream]) -> void:
	_loops = [light, heavy]
	_rushes = rushes
	_rush.bus = &"World"
	_rush.unit_size = 7.0
	_rush.max_db = 0.0
	_rush.max_distance = 90.0
	add_child(_rush)
	for i in 2:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"Engine"
		p.unit_size = 5.0
		p.max_db = -6.0
		p.max_distance = 80.0
		p.volume_db = -60.0
		add_child(p)
		_voices.append(p)

## In this world from now on, or in none: null.
func enter(world: Node3D, id: String, car: RigidBody3D, visual: Node3D, camera: Camera3D) -> void:
	clear()
	_car = car
	_camera = camera
	_on = world != null and car != null and "_edges" in world and "_ext" in world and most_in(id) > 0
	if not _on:
		_world = null
		_net = null
		return
	if visual:
		_full = Vector2(float(visual.dims.get("length", 4.5)), float(visual.dims.get("width", 1.9))) * 0.5
	if world != _world or _net == null:
		_net = Net.new()
		_net.setup(world)
	_world = world
	_id = id
	_street = null
	for n: Node in world._ext:
		if "_mats" in n and n._mats is Dictionary and (n._mats as Dictionary).has("street"):
			_street = n._mats.street
	_last = Vector3.INF
	_pick_t = 0.0
	suit()

func leave() -> void:
	enter(null, "", null, null, null) # the vehicle may be gone already

func suit() -> void:
	if _world:
		Light.suit(_world, _mats)

func set_tier(t: int) -> void:
	_tier = t
	for n in _near:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if t > 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	while rides.size() > most_in(_id):
		_remove(rides[-1])

func most_in(id: String) -> int:
	return (COUNT.get(id, REST) as Array)[_tier]

func clear() -> void:
	while not rides.is_empty():
		_remove(rides[-1])
	_at_node.clear()
	for n in _near + [_far, _blob] as Array[MultiMeshInstance3D]:
		n.visible = false
	for p in _voices:
		p.stop()
	_rush.stop()
	_rush_of = null
	_rush_wait.clear()

func _remove(r: Ride) -> void:
	_free_body(r)
	rides.erase(r)
	for n: String in _at_node:
		(_at_node[n] as Array).erase(r)

# --- coming and going ------------------------------------------------------------------------------------

func _reach() -> Vector3: ## closest and furthest to begin at, and where they go
	return Vector3(60.0, 215.0, 250.0) if _id == "city" else Vector3(160.0, 380.0, 450.0)

func _seen(p: Vector3) -> bool:
	return _camera != null and _camera.is_position_in_frustum(p)

func _fill(dt: float) -> void:
	var here := _car.global_position
	var fresh := _last == Vector3.INF or here.distance_to(_last) > 60.0
	_last = here
	var q := _reach()
	if fresh:
		for r in rides.duplicate():
			if r.pos.distance_to(here) > q.z or r.pos.distance_to(here) < 14.0:
				_remove(r)
		_pick_t = 0.0
	_pick_t -= dt
	if _pick_t <= 0.0:
		_pick_t = 1.0
		_pick.clear()
		for i in _net.starts.size():
			if _net.starts[i].distance_squared_to(here) < q.y * q.y:
				_pick.append(i)
		for r in rides.duplicate():
			var far: float = r.pos.distance_to(here)
			if far > q.z or (far > 60.0 and (r.held > 25.0 or r.state == Is.HIT) and not _seen(r.pos)):
				_remove(r)
	if _pick.is_empty():
		return
	var tries := 400 if fresh else 5
	while tries > 0 and rides.size() < most_in(_id):
		tries -= 1
		_begin(_pick[randi() % _pick.size()], here, 26.0 if fresh else q.x, fresh)

func _begin(i: int, here: Vector3, near: float, anywhere: bool) -> void:
	var p := _net.starts[i]
	var far := p.distance_to(here)
	if far < near:
		return
	# Most on the street the player looks along, some in those beside it.
	if _id == "city":
		var ahead := -_car.global_basis.z
		var beside := absf(ahead.x * (p.z - here.z) - ahead.z * (p.x - here.x))
		if beside > 22.0 and (far > 150.0 or randf() < 0.75):
			return
	if not anywhere:
		var moving := _car.linear_velocity
		if moving.length() > 8.0 and moving.dot(p - here) < 0.0 and randf() < 0.7: # rather where the player is going
			return
		if far < (150.0 if _id == "city" else 330.0) and _seen(p):
			return
	var r := Ride.new()
	r.edge = _net.start_edge[i]
	r.dir = 1 if randf() < 0.5 else -1
	var e: Dictionary = _net.edges[r.edge]
	r.lane = randi() % int(e.lanes)
	r.d = _net.start_d[i] if r.dir > 0 else float(e.L) - _net.start_d[i]
	r.d = clampf(r.d, _net.begin(r.edge, r.dir) + 1.0, _net.end(r.edge, r.dir) - 9.0)
	r.pos = _net.lane(r.edge, r.dir, r.lane, r.d)
	for o in rides:
		if o.pos.distance_squared_to(r.pos) < 400.0:
			return
	if _id != "city" and _narrow(r.edge) and randf() < 0.5:
		return
	var mix := MIX_CITY if _id == "city" else MIX_REST
	var x := randf()
	for k in mix.size():
		x -= mix[k]
		if x <= 0.0:
			r.kind = k
			break
	if (_narrow(r.edge) and r.kind in [3, 4]) or (r.kind == 2 and not _net.wide[r.edge]):
		r.kind = 0
	var m: Dictionary = _models[r.kind]
	_made += 1
	r.id = _made
	r.half = Vector2(m.half[0], m.half[1])
	r.axle = (float(m.axles[0]) + float(m.axles[1])) * 0.5
	r.radius = m.radius
	r.mass = m.mass
	r.paint = randi() % PAINTS.size()
	r.eager = randf_range(0.86, 1.10)
	r.pull = 1.3 if r.kind in [3, 4] else 3.0 if r.kind == 5 else 2.2
	_choose(r)
	r.v = minf(_wish(r), _net.limit(r.edge, r.dir, r.d)) * 0.8
	rides.append(r)

func _narrow(edge: int) -> bool:
	return float(_net.edges[edge].hw) < 3.35

## m/s on an open road.
func _wish(r: Ride) -> float:
	var e: Dictionary = _net.edges[r.edge]
	var top := 12.5 if _id == "city" else 12.0 if float(e.walk) > 0.0 else 10.0 if not _net.wide[r.edge] else 13.0 if _narrow(r.edge) else 18.5
	return top * r.eager * (0.88 if r.kind in [3, 4] else 1.0)

func _choose(r: Ride) -> void:
	r.next = _net.onward(r.edge, r.dir, r.lane, r.kind in [2, 3, 4])
	r.node = _net.goes_to(r.edge, r.dir)
	r.curve = _net.curve(r.edge, r.dir, r.lane, r.next)
	r.curve_l = 0.0
	for i in Net.STEPS:
		r.curve_l += r.curve[i].distance_to(r.curve[i + 1])
	r.go = false

# --- the way ---------------------------------------------------------------------------------------------

func _on_curve(c: PackedVector3Array, u: float) -> Vector3:
	var f := clampf(u, 0.0, 1.0) * Net.STEPS
	var i := mini(int(f), Net.STEPS - 1)
	return c[i].lerp(c[i + 1], f - i)

## The place `o` m further on (or back) on its way.
func at(r: Ride, o: float, shift: float) -> Vector3:
	var x := r.d + o
	if not r.turning:
		var end := _net.end(r.edge, r.dir)
		if x <= end:
			var start := _net.begin(r.edge, r.dir)
			if x < start and not r.was.is_empty():
				var l := maxf(r.was[0].distance_to(r.was[Net.STEPS]) * 1.08, 1.0)
				return _on_curve(r.was, 1.0 + (x - start) / l)
			return _net.lane(r.edge, r.dir, r.lane, x, shift)
		x -= end
	elif x < 0.0:
		return _net.lane(r.edge, r.dir, r.lane, _net.end(r.edge, r.dir) + x, shift)
	if x <= r.curve_l:
		return _on_curve(r.curve, x / r.curve_l)
	return _net.lane(r.next[0], r.next[1], r.next[2], _net.begin(r.next[0], r.next[1]) + x - r.curve_l)

func _pose(r: Ride, back: float) -> Transform3D:
	var a := at(r, r.axle - back, r.shift + r.slide * r.axle)
	var b := at(r, -r.axle - back, r.shift - r.slide * r.axle)
	var z := (b - a).normalized()
	if not z.is_finite() or z.length_squared() < 0.5:
		z = Vector3.BACK
	var x := Vector3.UP.cross(z).normalized()
	var basis := Basis(x, z.cross(x), z)
	if r.kind == 5: # a bike leans into the bend
		var c := at(r, r.axle + 5.0 - back, r.shift)
		var turn := Vector2(-z.x, -z.z).angle_to(Vector2(c.x - a.x, c.z - a.z))
		basis = basis.rotated(z, -clampf(turn * r.v * r.v * 0.035, -0.5, 0.5))
	return Transform3D(basis, (a + b) * 0.5)

# --- driving ---------------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not _on or not is_instance_valid(_car) or not is_instance_valid(_world):
		return
	var t0 := Time.get_ticks_usec()
	_tick += 1
	_fill(dt)
	for i in rides.size():
		var r := rides[i]
		if r.state == Is.DRIVING or r.state == Is.LOOSE:
			if (_tick + r.id) % THINK == 0:
				_think(r, dt * THINK)
			_drive(r, dt)
		if r.body:
			_solid(r, dt)
	cost += Time.get_ticks_usec() - t0

func _drive(r: Ride, dt: float) -> void:
	r.v = maxf(0.0, r.v + r.a * dt)
	r.d += r.v * dt
	r.spin = fmod(r.spin + r.v * dt / r.radius, TAU)
	var side := r.shift
	r.shift = move_toward(r.shift, r.shift_to, dt * minf(r.v * 0.6, 1.8))
	r.slide = lerpf(r.slide, clampf((r.shift - side) / maxf(r.v * dt, 0.001), -0.6, 0.6) if r.v > 0.1 else r.slide, minf(dt * 5.0, 1.0))
	if r.turning:
		if r.d >= r.curve_l:
			r.d += _net.begin(r.next[0], r.next[1]) - r.curve_l
			r.was = r.curve
			r.edge = r.next[0]
			r.dir = r.next[1]
			r.lane = r.next[2]
			r.turning = false
			_choose(r)
	elif r.d >= _net.end(r.edge, r.dir):
		r.d -= _net.end(r.edge, r.dir)
		r.turning = true
		r.shift = 0.0
		r.shift_to = 0.0

func _follow(r: Ride, gap: float, v: float) -> float:
	var want := GAP + maxf(0.0, r.v * TIME + r.v * (r.v - v) / (2.0 * sqrt(r.pull * 2.6)))
	return -r.pull * pow(want / maxf(gap, 0.3), 2.0)

func _think(r: Ride, dt: float) -> void:
	r.pos = at(r, 0.0, r.shift)
	var wish := _wish(r)
	var look := r.v * r.v / 4.6 + 10.0
	# slower for bends and for the turn at the junction
	var end := _net.end(r.edge, r.dir)
	var to_end := end - r.d if not r.turning else 0.0
	var top := wish
	if not r.turning:
		var o := 0.0
		while o <= minf(look, to_end):
			top = minf(top, sqrt(pow(_net.limit(r.edge, r.dir, r.d + o), 2.0) + 4.4 * o))
			o += 8.0
	var bend := clampf(sqrt(Net.GRIP * r.curve_l / maxf(absf(r.next[3]), 0.05)), 3.6, wish)
	if to_end < look + 6.0:
		top = minf(top, sqrt(bend * bend + 4.4 * maxf(to_end, 0.0)))
	var push := r.pull * (1.0 - pow(r.v / maxf(top, 0.5), 4.0)) if r.v < top * 1.05 else -minf((r.v - top) * 1.6, 5.0)
	# those in front
	var stuck := false
	for o in rides:
		if o == r or o.state != Is.DRIVING or o.pos.distance_squared_to(r.pos) > 4900.0:
			continue
		var gap := INF
		if o.edge == r.edge and o.dir == r.dir and o.lane == r.lane and o.turning == r.turning:
			if o.turning and o.next[0] != r.next[0]:
				gap = o.d - r.d if o.d > r.d and o.d < 7.0 else INF
			else:
				gap = o.d - r.d if o.d > r.d or (o.d == r.d and o.id < r.id) else INF
		elif o.turning and not r.turning and o.edge == r.edge and o.dir == r.dir and o.lane == r.lane and (o.next[0] == r.next[0] or o.d < 7.0):
			gap = to_end + o.d
		elif not o.turning and o.edge == r.next[0] and o.dir == r.next[1] and o.lane == r.next[2]:
			gap = (to_end + r.curve_l if not r.turning else r.curve_l - r.d) + o.d - _net.begin(o.edge, o.dir)
		if gap < INF:
			push = minf(push, _follow(r, gap - r.half.x - o.half.x, o.v))
	# the player, and whoever was hit: anything on the way itself
	var ahead := _in_way(r, look + 8.0)
	if ahead.x < INF:
		# behind one that stands still it leaves room to pull out
		push = minf(push, _follow(r, maxf(ahead.x - (2.8 if ahead.y < 0.6 and r.shift_to == 0.0 else 0.0), 0.2), ahead.y))
		stuck = ahead.y < 0.6 and r.v < 0.6 and ahead.x < 11.0
	r.held = r.held + dt if r.v < 0.3 else 0.0
	if stuck and r.held > 3.5 and r.shift_to == 0.0:
		_go_round(r)
	elif r.shift_to != 0.0 and _clear_beside(r):
		r.shift_to = 0.0
	# the junction
	if r.go and not r.turning and _net.lights.has(r.node) and _green(r) == 0 and to_end > r.v * r.v / 9.0 + 0.5:
		r.go = false # too slow for this green
		(_at_node[r.node] as Array).erase(r)
	if not r.turning and to_end < look + 6.0 and not r.go:
		r.go = _may_go(r, to_end)
		if not r.go:
			push = minf(push, _follow(r, maxf(to_end - r.half.x + GAP - 0.4, 0.2), 0.0))
	r.a = clampf(push, -8.0, r.pull)
	r.braking = r.a < -0.7 or r.v < 0.2

## Distance to and speed of the closest obstacle that is no lane-keeping ride, bumper to bumper. x = INF: none.
func _in_way(r: Ride, look: float) -> Vector2:
	var best := Vector2(INF, 0.0)
	var f := heading(r)
	var cp := _car.global_position
	if cp.distance_squared_to(r.pos) < (look + 12.0) * (look + 12.0) and absf(cp.y - r.pos.y) < 5.0:
		best = _block(r, cp, _car.global_basis, _full, _car.linear_velocity.dot(f), look)
	for o in rides:
		if (o.state == Is.HIT or o.state == Is.BACK) and o != r and o.pos.distance_squared_to(r.pos) < look * look:
			var b := _block(r, o.pos, o.from.basis, o.half, 0.0, look)
			if b.x < best.x:
				best = b
	return best

func heading(r: Ride) -> Vector3:
	return (at(r, 1.5, r.shift) - at(r, -1.5, r.shift)).normalized()

func _block(r: Ride, p: Vector3, basis: Basis, half: Vector2, v: float, look: float) -> Vector2:
	var o := 0.0
	var inv := basis.inverse()
	while o < look:
		var q := inv * (at(r, o, r.shift_to) - p)
		if absf(q.x) < half.y + r.half.y + 0.25 and absf(q.z) < half.x + 0.4:
			return Vector2(maxf(o - r.half.x, 0.05), maxf(v, 0.0))
		o += 1.5 if o < 12.0 else 3.0
	return Vector2(INF, 0.0)

## Past what stands in the way, on the side of the oncoming traffic when nobody comes.
func _go_round(r: Ride) -> void:
	var e: Dictionary = _net.edges[r.edge]
	if r.turning or _net.end(r.edge, r.dir) - r.d < 22.0:
		return
	for o in rides:
		if o != r and o.edge == r.edge and not o.turning:
			var along := (float(e.L) - o.d if o.dir != r.dir else o.d) - r.d
			if along > -6.0 and along < 60.0 and (o.dir != r.dir or o.lane < r.lane):
				return
	var out := float(e.hw) * (2 * r.lane + 1) / (2.0 * float(e.lanes)) # m from the middle
	r.shift_to = -minf(_full.y + r.half.y + 1.3, out + float(e.hw) - r.half.y - 0.3)
	if _in_way(r, 22.0).x < INF: # there is no room
		r.shift_to = 0.0
		r.held = 0.0

func _clear_beside(r: Ride) -> bool:
	var keep := r.shift_to
	r.shift_to = 0.0
	var free := _in_way(r, 14.0).x == INF
	if free:
		var q := r.from.basis.inverse() * (_car.global_position - r.pos) if r.body else Vector3(0, 0, 99)
		free = not (absf(q.x) < 5.0 and absf(q.z) < _full.x + r.half.x + 1.5)
	r.shift_to = keep
	return free

func _green(r: Ride) -> int: ## 2 go, 1 amber, 0 stop
	var h := _net.heading(r.edge, r.dir, _net.end(r.edge, r.dir))
	var t := fposmod(signal_t / CYCLE + (0.5 if absf(h.x) > absf(h.z) else 0.0), 1.0)
	return 2 if t < 0.40 else 1 if t < 0.48 else 0

func _may_go(r: Ride, to_end: float) -> bool:
	if _net.lights.has(r.node):
		var g := _green(r)
		if g == 0 or (g == 1 and to_end > r.v * r.v / 7.0):
			return false
	if to_end > maxf(r.v * r.v / 5.0, 5.0) + 5.0:
		return false
	if not _at_node.has(r.node):
		_at_node[r.node] = []
	var users: Array = _at_node[r.node]
	for i in range(users.size() - 1, -1, -1):
		var o: Ride = users[i]
		if o == r or o.state == Is.HIT or (o.node != r.node and (o.d - _net.begin(o.edge, o.dir)) > o.half.x + 1.0):
			users.remove_at(i)
		elif o.edge == r.edge and o.dir == r.dir and o.node == r.node:
			continue # in front, on the same road
		elif _cross(o.curve if o.node == r.node else o.was, r.curve, o.half.y + r.half.y + 0.5):
			return false
	# never stop in the middle: there must be room behind the junction
	for o in rides:
		if o.edge == r.next[0] and o.dir == r.next[1] and o.lane == r.next[2] and not o.turning and o.v < 2.0 and o.d - _net.begin(o.edge, o.dir) < r.half.x * 2.0 + o.half.x + 3.0:
			return false
	users.append(r)
	return true

func _cross(a: PackedVector3Array, b: PackedVector3Array, room: float) -> bool:
	for p in a:
		for q in b:
			if p.distance_squared_to(q) < room * room:
				return true
	return false

# --- solid ones ------------------------------------------------------------------------------------------

func _give_bodies() -> void:
	var here := _car.global_position
	for r in rides:
		var near := r.pos.distance_squared_to(here) < SOLID * SOLID
		if near and r.body == null:
			for b in _bodies:
				if b.get_meta(&"free"):
					_take_body(r, b)
					break
		elif not near and r.body and r.state == Is.DRIVING:
			_free_body(r)

func _take_body(r: Ride, b: RigidBody3D) -> void:
	r.body = b
	b.set_meta(&"free", false)
	var h := float(_models[r.kind].height)
	var c := b.get_child(0) as CollisionShape3D
	(c.shape as BoxShape3D).size = Vector3(r.half.y * 2.0, h - 0.08, r.half.x * 2.0 - 0.1)
	c.position.y = h * 0.5 + 0.04
	b.mass = r.mass
	b.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	b.center_of_mass = Vector3(0, minf(h * 0.32, 0.8), 0)
	for ax in ["angular_x", "angular_z"]: # a rider is pushed aside, never thrown down
		b.set("axis_lock_" + ax, r.kind == 5)
	b.freeze = true
	b.global_transform = _pose(r, 0.0)
	b.reset_physics_interpolation()
	b.collision_layer = 2
	b.collision_mask = 3

func _free_body(r: Ride) -> void:
	if r.body == null:
		return
	r.body.freeze = true
	r.body.collision_layer = 0
	r.body.collision_mask = 0
	r.body.set_meta(&"free", true)
	r.body = null

func _solid(r: Ride, dt: float) -> void:
	var b := r.body
	match r.state:
		Is.DRIVING:
			r.from = _pose(r, 0.0)
			b.global_transform = r.from
			if _touching(r, 0.22 + (_car.linear_velocity - heading(r) * r.v).length() * dt * 3.0):
				# Let go before the two meet, so that the knock is shared by weight.
				r.state = Is.LOOSE
				r.t = 0.0
				b.freeze = false
				b.linear_velocity = -r.from.basis.z * r.v
				b.angular_velocity = Vector3.ZERO
		Is.LOOSE:
			r.t += dt
			if _car in b.get_colliding_bodies():
				r.state = Is.HIT
				r.t = 0.0
			elif not _touching(r, 0.5) or r.t > 1.5:
				b.freeze = true
				r.state = Is.DRIVING
		Is.HIT:
			r.from = b.global_transform
			r.pos = r.from.origin
			r.v = b.linear_velocity.length()
			var still := r.v < 0.25 and b.angular_velocity.length() < 0.25
			r.t = r.t + dt if still else 0.0
			if r.t > 2.5 and r.pos.distance_to(_car.global_position) > 7.0:
				_come_back(r)
		Is.BACK:
			r.t += dt
			var k := smoothstep(0.0, 2.0, r.t)
			var to := _pose(r, 0.0)
			b.global_transform = Transform3D(Basis(r.from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), k)), r.from.origin.lerp(to.origin, k))
			r.pos = b.global_position
			if r.t >= 2.0:
				r.state = Is.DRIVING
				r.v = 0.0
				r.a = 0.0

## Drives back into its lane if it stands on its wheels and not far from it, else it stays until nobody looks.
func _come_back(r: Ride) -> void:
	var home := at(r, 0.0, 0.0)
	var f := heading(r)
	var along := (r.pos - home).dot(f)
	if r.from.basis.y.y < 0.85 or absf(r.pos.y - home.y) > 1.5 or r.turning:
		r.t = -4.0
		return
	var d := clampf(r.d + along + 3.0, _net.begin(r.edge, r.dir) + 1.0, _net.end(r.edge, r.dir) - 1.0)
	var p := _net.lane(r.edge, r.dir, r.lane, d)
	var turned := (-r.from.basis.z).dot(f)
	if p.distance_to(r.pos) > 9.0 or turned < 0.3 or p.distance_to(_car.global_position) < 7.0:
		r.t = -4.0
		return
	for o in rides:
		if o != r and o.pos.distance_to(p) < 9.0:
			r.t = 0.5
			return
	r.d = d
	r.shift = 0.0
	r.shift_to = 0.0
	r.state = Is.BACK
	r.t = 0.0
	r.body.freeze = true

func _touching(r: Ride, room: float) -> bool:
	var q := r.from.affine_inverse() * _car.global_position
	if absf(q.y) > 3.5:
		return false
	var b := r.from.basis.inverse() * _car.global_basis
	var ex := absf(b.x.x) * _full.y + absf(b.z.x) * _full.x
	var ez := absf(b.x.z) * _full.y + absf(b.z.z) * _full.x
	return absf(q.x) < ex + r.half.y + room and absf(q.z) < ez + r.half.x + room

# --- to be seen and heard --------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if not _on or not is_instance_valid(_car) or not is_instance_valid(_world):
		return
	var t0 := Time.get_ticks_usec()
	signal_t += dt
	if _street:
		_street.set_shader_parameter(&"signal_time", signal_t)
	_give_bodies()
	var eye := _camera.global_position
	var origin := eye.snappedf(1.0)
	var n := PackedInt32Array()
	n.resize(_near.size() + 2)
	for m in _near + [_far, _blob] as Array[MultiMeshInstance3D]:
		m.position = origin
	var sides := _camera.get_frustum()
	var back := (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second
	var detail: float = DETAIL[_tier]
	var ear := [null, null]
	var ear_d := [6400.0, 6400.0]
	for r in rides:
		var x: Transform3D
		if r.body == null and r.pos.distance_squared_to(eye) > 2500.0 and _outside(sides, r.pos, 9.0):
			continue # where it was at the last look around is close enough
		if r.state == Is.HIT or r.state == Is.BACK:
			x = r.body.get_global_transform_interpolated() if r.body else r.from
		else:
			x = _pose(r, r.v * back)
			r.pos = x.origin
			if not r.body:
				r.from = x
		var away := x.origin.distance_squared_to(eye)
		if away < ear_d[0]:
			ear_d[1] = ear_d[0]; ear[1] = ear[0]; ear_d[0] = away; ear[0] = r
		elif away < ear_d[1]:
			ear_d[1] = away; ear[1] = r
		if away > 900.0 and _outside(sides, x.origin, 7.0):
			continue
		x.origin -= origin
		var lights := 0
		if r.state == Is.HIT:
			lights = 6
		else:
			lights = (1 if r.braking else 0) + (0 if r.turning == false and _net.end(r.edge, r.dir) - r.d > 45.0 else 2 if r.next[3] < -0.6 else 4 if r.next[3] > 0.6 else 0)
			if r.shift_to != 0.0:
				lights |= 2
		var ahead := at(r, r.axle + 4.0, r.shift) - origin
		var l := x.affine_inverse() * ahead
		r.steer = lerpf(r.steer, clampf(atan2(l.x, -l.z) * 1.4, -0.6, 0.6) if r.state == Is.DRIVING else 0.0, minf(dt * 8.0, 1.0))
		var data := Color(r.spin, r.steer, lights + 8 * r.kind, r.paint)
		var many := _near[r.kind].multimesh if away < detail * detail and n[r.kind] < 14 else _far.multimesh
		var k := r.kind if many != _far.multimesh else _near.size()
		if n[k] < many.instance_count:
			many.set_instance_transform(n[k], x)
			many.set_instance_custom_data(n[k], data)
			n[k] += 1
		if away < 19600.0 and x.basis.y.y > 0.8:
			var j := n[_near.size() + 1]
			_blob.multimesh.set_instance_transform(j, x * Transform3D(Basis.from_scale(Vector3(r.half.y * 2.0, 1.0, r.half.x * 2.0)), Vector3(0, 0.03, 0)))
			n[_near.size() + 1] = j + 1
	for i in n.size():
		var m: MultiMeshInstance3D = _near[i] if i < _near.size() else _far if i == _near.size() else _blob
		m.multimesh.visible_instance_count = n[i]
		m.visible = n[i] > 0
	_sound(ear, dt)
	_passing(ear, dt)
	cost += Time.get_ticks_usec() - t0

func _outside(sides: Array[Plane], p: Vector3, room: float) -> bool:
	for s in sides:
		if s.distance_to(p) > room:
			return true
	return false

## The rush of air when one of the two closest goes by at speed.
func _passing(ear: Array, dt: float) -> void:
	for id: int in _rush_wait.keys():
		_rush_wait[id] -= dt
		if _rush_wait[id] <= 0.0:
			_rush_wait.erase(id)
	if _rush.playing:
		if _rush_of:
			_rush.global_position = _rush_of.pos + Vector3.UP * 0.6
		return
	_rush_of = null
	if _rushes.is_empty():
		return
	for r: Ride in ear:
		if r == null or r.state != Is.DRIVING or _rush_wait.has(r.id):
			continue
		var way := r.pos - _car.global_position
		var speed := -r.from.basis.z * r.v - _car.linear_velocity
		var fast := speed.length()
		if fast < 9.0:
			continue
		var left := -way.dot(speed) / (fast * fast)
		if left < 0.1 or left > RUSH_AT or (way + speed * left).length() > 7.0:
			continue
		_rush_wait[r.id] = 3.0
		_rush_of = r
		_rush.stream = _rushes[randi() % _rushes.size()]
		_rush.pitch_scale = randf_range(0.92, 1.08) * (0.85 if r.kind in [3, 4] else 1.0)
		_rush.volume_db = lerpf(-14.0, 0.0, clampf((fast - 9.0) / 35.0, 0.0, 1.0))
		_rush.global_position = r.pos
		_rush.play(RUSH_AT - left)
		return

func _sound(ear: Array, dt: float) -> void:
	for i in _voices.size():
		var p := _voices[i]
		var r: Ride = ear[i]
		if r == null:
			p.volume_db = move_toward(p.volume_db, -60.0, dt * 80.0)
			if p.volume_db <= -59.0 and p.playing:
				p.stop()
			continue
		var s := _loops[1 if r.kind in [3, 4] else 0]
		if p.stream != s or int(p.get_meta(&"of", 0)) != r.id:
			p.stream = s
			p.set_meta(&"of", r.id)
			p.volume_db = -40.0
		if not p.playing:
			p.play(randf() * 0.4)
		p.global_position = r.pos + Vector3.UP * 0.6
		var g := r.v / 4.5
		p.pitch_scale = clampf(0.62 + 0.42 * (g - floorf(g) if g > 1.0 else g) + 0.03 * (r.id % 5), 0.4, 1.4)
		p.volume_db = lerpf(p.volume_db, -14.0 + clampf(r.a, -1.0, 2.0) * 2.0, minf(dt * 4.0, 1.0))
