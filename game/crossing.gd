extends Node
## Drives from one world into the next (Free Roam). Which roads lead where is world data: exits() in worlds/open_world.gd.
##
## 1. On the exit road the next world is built by a thread, outside the scene tree.
## 2. It is moved into a room of its own (game/world_stage.gd) in small slices: collision shapes, bodies, meshes, then a look at its sky.
## 3. On the swap line, deep in the tunnel and out of sight of either end, the screen changes rooms and the car is carried over within one
##    physics step. The tunnel looks the same in both.
## 4. The world left behind stays ready for a few metres, in case the car rolls back, and is then taken apart in slices.
## Turning round before the line drops the next world again. If it is late, the car is slowed and the picture fades to a card with the
## name of the place until it is there.

const Stage := preload("res://game/world_stage.gd")
const Worlds := preload("res://game/worlds.gd")
const RoadMap := preload("res://ui/road_map.gd")
const UI := preload("res://ui/apex_ui.gd")

enum Phase { IDLE, BUILDING, OPENING, WARMING, READY, FAILED }

const SLICE_US := 2000 ## work per frame while opening or taking apart a world
const BACK := 15.0 ## m towards the line, after having gone away from it, that count as wanting to cross
const GIVE_UP := 120.0 ## m away from the line that count as turning back
const LET_GO := 25.0 ## the same just after a crossing: how long the world behind is kept
const PAST := 80.0 ## m beyond the start of the approach at which the exit is left
const HYSTERESIS := 0.5 ## m past the line, so that a car parked on it does not go back and forth
const EASE := 4.5 ## m/s2 of braking when the world is late
const SHORT := 50.0 ## m before the closed end where a waiting car stands
const COVER := 160.0 ## m before the closed end from where the change has to be hidden
const FADE := 0.5

## Tests: extra ms of loading.
static var delay_ms := 0

var phase := Phase.IDLE
## Figures of the last crossing for game/dev_stats.gd and tests: ms from start to ready, longest slice of work in ms, crossings so far.
var load_ms := 0
var worst_slice := 0.0
var count := 0

var _m: Node
var _thread: Thread
var _job: Job ## the next world, or the last one while the car is still close to the line
var _exit := {}
var _far := -INF ## greatest distance to the line since the last change of mind
var _near := INF ## smallest since loading began
var _keep := GIVE_UP
var _last := INF
var _closed := "" ## exit whose world could not be opened, until the car leaves it
var _graves: Array[Job] = []
var _t0 := 0
var _frame := -1
var _warm_n := 0
var _cover := 0.0
var _hide := false
var _layer := CanvasLayer.new()
var _card := ColorRect.new()
var _name := Label.new()
var _bar := ColorRect.new()

## Everything about one world on its way in or out.
class Job:
	var entry := {}
	var world: Node3D
	var stage: Stage
	var into := {} ## the exit of that world the car comes out of
	var change := Transform3D.IDENTITY ## from the present world's coordinates to that one's
	var map := {}
	var time := 0
	var tier := 0
	var kids: Array[Node] = [] ## parts of the world not in the tree yet
	var shapes: Array[Shape3D] = []
	var probe := RID()
	var dropped := false
	var slowed := 0

func setup(main: Node) -> void:
	_m = main

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	process_priority = 90 # after the world has moved with the camera, before the camera moves again
	_layer.layer = 0 # over the picture, under the HUD
	_card.color = Color(0.075, 0.068, 0.058)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_name.add_theme_font_override("font", UI.font(700))
	_name.add_theme_font_size_override("font_size", 52)
	_name.add_theme_color_override("font_color", UI.TEXT)
	_name.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bar.color = UI.ACCENT
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	add_child(_layer)
	_layer.add_child(_card)
	_card.add_child(_name)
	_card.add_child(_bar)
	_layer.hide()

func _exit_tree() -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	if _job:
		_bury(_job)
		_job = null
	while not _graves.is_empty():
		_dig(1 << 30)

## True while a second world is in memory or on its way.
func busy() -> bool:
	return _thread != null or _job != null or not _graves.is_empty()

## 0..1, for the card.
func progress() -> float:
	match phase:
		Phase.BUILDING:
			return 0.7 * (1.0 - exp(-(Time.get_ticks_msec() - _t0) / 4000.0))
		Phase.OPENING, Phase.WARMING:
			return 0.85
	return 1.0

# --- decisions, once per physics tick --------------------------------------------------------------------

## Called by the game in Free Roam before the car takes its step. road: nearest_road() of the car.
func step(dt: float, road: Dictionary) -> void:
	var world: Node3D = _m.world
	var car: RigidBody3D = _m.car
	var first := Engine.get_process_frames() != _frame
	_frame = Engine.get_process_frames()
	if not world.has_method("exit_distance"):
		return
	var p := car.global_position
	var d: float = world.exit_distance(p)
	if d == INF:
		return
	var e: Dictionary = (world.exits() as Array[Dictionary])[world.nearest_exit(p)]
	if not is_same(e, _exit) and phase != Phase.IDLE and d > float(e.approach_distance):
		cancel()
	if phase == Phase.IDLE:
		if not is_same(e, _exit):
			_exit = e
			_far = -INF
		_far = maxf(_far, d)
		if _closed == e.id:
			if d > float(e.approach_distance) + PAST:
				_closed = ""
			else:
				_dead_end(d, dt)
		elif e.available and d < float(e.approach_distance) and d < _far - BACK and int(road.get("edge", -1)) == int(e.edge):
			_start(e)
		else:
			_show_cover(false, dt)
		return
	_near = minf(_near, d)
	if d > _near + _keep or d > float(e.approach_distance) + PAST:
		cancel()
		return
	if phase == Phase.READY:
		# The first tick of a frame: the second one then gives the drawn position something to move from.
		if d < -HYSTERESIS and (first or d < -2.0):
			if d > float(e.end) + COVER or _cover >= 1.0:
				_swap()
			else:
				_show_cover(true, dt)
			return
		_show_cover(false, dt)
		return
	if phase == Phase.FAILED:
		_closed = e.id
		_forget()
		_m.hud.message("The road to %s is closed" % e.name, 3.0)
		return
	_wait_for_it(d, dt)

## The world is late: ease off in time to stand before the closed end, and cover up before the change would show.
func _wait_for_it(d: float, dt: float) -> void:
	if _ease_off(d):
		_job.slowed += 1
	_show_cover(d < float(_exit.end) + COVER, dt)

## Slows a car that is heading for the closed end. The way back stays free.
func _ease_off(d: float) -> bool:
	var car: RigidBody3D = _m.car
	var going_in := d < _last - 0.001
	_last = d
	var most := sqrt(2.0 * EASE * maxf(d - float(_exit.end) - SHORT, 0.0))
	if car.speed > maxf(most, 1.5):
		if not going_in:
			return false
		var need := clampf((car.speed - most) * 0.25 + 0.15, 0.0, 0.7)
		car.nitro = false
		if car.gear < 0 and car.auto_gears: # the pedals change places
			car.brake = 0.0
			car.throttle = need
		else:
			car.throttle = 0.0
			car.brake = maxf(car.brake, need)
		return true
	if most < 2.0 and car.throttle > 0.0 and car.gear > 0 and _faces_end():
		car.throttle = 0.0
		car.handbrake = 1.0
		return true
	return false

func _faces_end() -> bool:
	return (-_m.car.global_basis.z as Vector3).dot(-(_exit.leave as Transform3D).basis.z) > 0.0

## The world behind this exit is broken: whoever drives on is turned round.
func _dead_end(d: float, dt: float) -> void:
	_ease_off(d)
	var hide := d < float(_exit.end) + COVER
	_show_cover(hide, dt)
	if hide and _cover >= 1.0:
		var portal: Transform3D = _exit.portal
		_m._put_car(_m.world.road_transform(portal.origin - portal.basis.z * -20.0, portal.basis.z))
		_m.hud.message("The road to %s is closed" % _exit.name, 3.0)

func _show_cover(on: bool, dt: float) -> void:
	_hide = on
	if on == (_cover >= 1.0) and on != (_cover <= 0.0):
		return
	_cover = move_toward(_cover, 1.0 if on else 0.0, dt / FADE)
	_layer.visible = _cover > 0.0
	_card.modulate.a = _cover
	_name.text = str(_exit.get("name", ""))

## Forgets about crossing: turned back, travelled away, left for the menu.
func cancel() -> void:
	_forget()
	_closed = ""
	_exit = {}
	_far = -INF
	_cover = 0.0
	_layer.hide()

func _forget() -> void:
	phase = Phase.IDLE
	_near = INF
	_keep = GIVE_UP
	_far = -INF
	if _job == null:
		return
	_m.effects.drop_old_skids()
	if _thread:
		_job.dropped = true # taken apart as soon as its thread is through
	else:
		_bury(_job)
		_job = null

## Waits until there is no second world left (before the menu loads one of its own).
func settle() -> void:
	cancel()
	while busy():
		await get_tree().process_frame

# --- building --------------------------------------------------------------------------------------------

func _start(e: Dictionary) -> void:
	if busy():
		return
	_exit = e
	_near = INF
	_keep = GIVE_UP
	_t0 = Time.get_ticks_msec()
	worst_slice = 0.0
	var j := Job.new()
	j.entry = Worlds.find(e.to)
	if j.entry.is_empty():
		push_error("There is no world " + str(e.to))
		phase = Phase.FAILED
		return
	j.tier = Settings.tier
	_job = j
	phase = Phase.BUILDING
	var now: String = _m.world.time_names()[_m._time_i]
	_thread = Thread.new()
	_thread.start(_build.bind(j, e, now), Thread.PRIORITY_LOW)

## On the thread. The world is in no tree, so it may be built and taken into parts here.
func _build(j: Job, e: Dictionary, time_name: String) -> void:
	if delay_ms > 0:
		OS.delay_msec(delay_ms)
	if j.dropped:
		return
	var w := Worlds.make(j.entry)
	if w == null or not w.has_method("exit_by_id"):
		if w:
			w.free()
		return
	w.call("set_quality", j.tier)
	var names: PackedStringArray = w.call("time_names")
	j.time = names.find(time_name)
	if j.time < 0:
		j.time = Worlds.default_time(j.entry, names)
	w.call("set_time_of_day", j.time)
	w.call("build")
	j.into = w.call("exit_by_id", e.to_exit)
	if not w.get("is_built") or j.into.is_empty():
		w.free()
		return
	j.change = w.call("carry", e, j.into, Transform3D.IDENTITY)
	j.map = describe(w)
	_place_detail(w, (j.into.arrive as Transform3D).origin + Vector3.UP * 2.0)
	for c in w.get_children():
		j.kids.append(c)
		if c is CollisionObject3D:
			for o in (c as CollisionObject3D).get_shape_owners():
				for i in (c as CollisionObject3D).shape_owner_get_shape_count(o):
					j.shapes.append((c as CollisionObject3D).shape_owner_get_shape(o, i))
	for i in range(j.kids.size() - 1, -1, -1):
		w.remove_child(j.kids[i])
	j.world = w

## What the maps show of a world.
static func describe(w: Node3D) -> Dictionary:
	var names := PackedStringArray()
	var spots := PackedVector2Array()
	var places: Array[Dictionary] = []
	places.assign(w.call("places"))
	for p in places:
		names.append(str(p.name))
		var at: Vector3 = (p.transform as Transform3D).origin
		spots.append(Vector2(at.x, at.z))
	var lines: Array[PackedVector2Array] = []
	lines.assign(w.call("map_lines"))
	var loop: PackedVector2Array = w.call("minimap_points")
	if loop.size() > 2:
		loop.append(loop[0])
	var box := Rect2()
	for l in lines:
		for q in l:
			box = box.expand(q) if box.has_area() else Rect2(q, Vector2.ONE)
	return {"loop": loop, "route": RoadMap.build([loop], UI.ACCENT, UI.INK), "near": RoadMap.build(lines, UI.TEXT, UI.INK, spots, UI.ACCENT),
		"far": RoadMap.build(lines, UI.TEXT, UI.INK), "box": box if box.has_area() else w.call("map_bounds"), "spots": spots, "names": names, "places": places, "lines": lines}

## Trees, bushes and rocks round the place of arrival, which the world would otherwise all sort out in its first frame.
static func _place_detail(w: Node3D, at: Vector3) -> void:
	if w.has_method("_update_layer"):
		for l: Dictionary in w.get("_layers"):
			w.call("_update_layer", l, at)

## Once per frame, whatever the game is doing.
func _process(_dt: float) -> void:
	if not _graves.is_empty():
		_dig(SLICE_US)
	if _cover > 0.0:
		_bar.size = Vector2(320.0 * progress(), 4.0)
		_bar.position = _card.size * 0.5 + Vector2(-160.0, 52.0)
	if _job == null:
		return
	if _thread:
		if _thread.is_alive():
			return
		_thread.wait_to_finish()
		_thread = null
		if _job.dropped or _job.world == null:
			if not _job.dropped:
				push_error("World %s did not build" % _job.entry.get("id", "?"))
				phase = Phase.FAILED
			if _job.world:
				_bury(_job)
			_job = null
			return
		phase = Phase.OPENING
		_m.quality.hold(1.0)
		_enter()
	var t := Time.get_ticks_usec()
	match phase:
		Phase.OPENING:
			_m.quality.hold(1.0)
			_open(t + SLICE_US)
		Phase.WARMING:
			_m.quality.hold(1.0)
			_warm_up()
		Phase.READY:
			_look()
	worst_slice = maxf(worst_slice, (Time.get_ticks_usec() - t) / 1000.0)

func _enter() -> void:
	var j := _job
	j.stage = Stage.new()
	_m._sim.add_child(j.stage)
	j.world.set_process(false)
	j.world.set_physics_process(false)
	j.world.set("focus", j.stage.eye)
	j.stage.add_child(j.world)
	_m.effects.prepare_carry()
	_look()

## Puts the parts into the room until the time is up. Physics builds a shape when it first enters a space, and a world has hundreds in
## one body. So each goes in alone first, on a body that is thrown away: the engine keeps what it has built.
func _open(until: int) -> void:
	var j := _job
	while not j.shapes.is_empty():
		if j.probe.is_valid():
			PhysicsServer3D.free_rid(j.probe)
		j.probe = PhysicsServer3D.body_create()
		PhysicsServer3D.body_set_mode(j.probe, PhysicsServer3D.BODY_MODE_STATIC)
		PhysicsServer3D.body_add_shape(j.probe, j.shapes.pop_back().get_rid())
		PhysicsServer3D.body_set_collision_layer(j.probe, 0)
		PhysicsServer3D.body_set_space(j.probe, j.stage.world_3d.space)
		if Time.get_ticks_usec() > until:
			return
	if j.probe.is_valid():
		PhysicsServer3D.free_rid(j.probe)
		j.probe = RID()
	while not j.kids.is_empty():
		var c: Node = j.kids.pop_back()
		j.world.add_child(c)
		if c is CollisionObject3D or Time.get_ticks_usec() > until:
			return
	if j.tier != Settings.tier:
		j.tier = Settings.tier
		j.world.call("set_quality", j.tier)
	j.world.set_process(true)
	j.world.set_physics_process(true)
	_warm_n = 0
	phase = Phase.WARMING

## A few frames for the world to sort out its detail for the place of arrival. Then its sky is drawn once: the light it gives is worked out
## the first time, which would be a hitch in the frame of the change. The shaders have been ready since the loading screen (shader_warmup.gd).
func _warm_up() -> void:
	var stage := _job.stage
	_look()
	_warm_n += 1
	if _warm_n == 4 and DisplayServer.get_name() != "headless":
		stage.eye.cull_mask = 0
		stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	elif _warm_n >= 8:
		stage.eye.cull_mask = 0xFFFFF
		phase = Phase.READY
		load_ms = Time.get_ticks_msec() - _t0

## The next world prepares its detail for where the camera will be. Before the car is in the part both tunnels share, that is the line.
func _look() -> void:
	var cam: Camera3D = _m.camera
	var d: float = _m.world.exit_distance(_m.car.global_position)
	if d < -float(_exit.end) - 20.0:
		_job.stage.eye.global_transform = _job.change * cam.global_transform
	else:
		_job.stage.eye.global_transform = (_job.into.arrive as Transform3D).translated(Vector3.UP * 2.0)

# --- the change ------------------------------------------------------------------------------------------

func _swap() -> void:
	var j := _job
	if j.tier != Settings.tier:
		j.tier = Settings.tier
		j.world.call("set_quality", j.tier)
	var old := Job.new()
	old.entry = Worlds.find(_m.world_id)
	old.world = _m.world
	old.stage = _m._stage
	old.into = _exit
	old.change = j.change.affine_inverse()
	old.map = _m._map
	old.time = _m._time_i
	old.tier = j.tier
	j.world.set("focus", null)
	old.world.set("focus", old.stage.eye)
	_m.cross(j.stage, j.world, j.entry, j.map, j.time, j.change)
	_exit = j.into
	_job = old
	_near = INF
	_keep = LET_GO
	_closed = ""
	count += 1

# --- taking apart ----------------------------------------------------------------------------------------

func _bury(j: Job) -> void:
	if j.probe.is_valid():
		PhysicsServer3D.free_rid(j.probe)
		j.probe = RID()
	j.shapes.clear()
	if j.world == null:
		return
	j.world.set_process(false)
	j.world.set_physics_process(false)
	j.kids.append_array(j.world.get_children())
	_graves.append(j)

func _dig(us: int) -> void:
	var j := _graves[0]
	var until := Time.get_ticks_usec() + us
	while not j.kids.is_empty():
		var c: Node = j.kids.pop_back()
		if is_instance_valid(c):
			c.free()
		if Time.get_ticks_usec() > until:
			return
	j.world.free()
	if j.stage:
		j.stage.free()
	_graves.pop_front()
