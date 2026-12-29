extends Node3D
## One race against rivals over a world's main route. game/main.gd makes it for every start and frees it with everything in it afterwards.
## Rivals (race_driver.gd) drive in road coordinates, not on the physics engine. Contact with the player is worked out here as well: level
## pushes shared by weight and with a limit, so a knock is felt but nobody is thrown into the air or pinned.

signal finished ## the player has crossed the line for the last time

const Line := preload("res://game/race_line.gd")
const Driver := preload("res://game/race_driver.gd")
const Dust := preload("res://game/race_dust.gd")
const RIVAL := "res://buggy/buggy_rival.tscn"
const FORMULA_RIVAL := "res://formula/formula_rival.tscn"
## Read in the background before the first race.
const FILES: Array[String] = [RIVAL, "res://buggy/buggy_rival.glb", "res://buggy/buggy_shadow.glb", "res://buggy/shaders/rival.gdshader",
	"res://buggy/tex_body.png", "res://buggy/tex_wear.png", "res://buggy/tex_digits.png", "res://buggy/tex_contact.png", "res://audio/wav/buggy_3000_on.wav",
	FORMULA_RIVAL, "res://formula/formula_rival.glb", "res://formula/formula_shadow.glb", "res://formula/shaders/rival.gdshader",
	"res://formula/tex_contact.png", "res://audio/wav/formula_8000_on.wav"]
const RIVALS := [3, 4, 5] ## per graphics level
const SKILL := [0.58, 0.85, 0.95] ## share of the quickest possible speed, per difficulty
const WAIT := [0.28, 0.06, 0.035] ## how much slower a rival far ahead of the player gets
const CHASE := [0.0, 0.06, 0.035] ## how much quicker one far behind gets. On Easy whoever has been passed stays passed
const SPREAD: Array[float] = [1.0, 0.982, 0.965, 0.945, 0.925]
const NAMES: PackedStringArray = ["Rook", "Sol", "Harper", "Vega", "Nomad"]
const AIM := 230.0 ## s a race should last
const ROW := 7.0 ## m between one box of the grid and the next
const MAX_KICK := 6.0 ## m/s a single knock may change the player's speed by
const REJOIN := 60.0 ## m of the route that may be left out by driving off it

var line: Line
var laps := 1
var goal := 0.0
var start_s := 0.0
var rivals: Array[Driver] = []
var me := Driver.new()
var everyone: Array[Driver] = []
var clock := 0.0
var running := false
var place := 1
## s to the one in front and to the one behind; negative when there is nobody.
var ahead := -1.0
var behind := -1.0
## The player left out part of the route: put it back at me.s.
var cut := false
## Work done here so far in microseconds, per physics tick and per drawn frame, for tests.
var cost_ticks := 0
var cost_frames := 0

var _car: RigidBody3D
var _camera: Camera3D
var _ground: Node3D ## game/effects.gd
var _two_wheels := false
var _full := Vector2(2.2, 0.95) ## the player's half length and width
var _iy := 2000.0
var _turn := 0
var _soft := 0.0 ## s without contact: just put back on the road, or wedged in
var _wedged := 0.0
var _cool := 0.0
var _wait := 0.06
var _chase := 0.06
var _ray := RayCast3D.new()
var _dust := Dust.new()
var _owed := PackedFloat32Array()
var _voices: Array[AudioStreamPlayer3D] = []
var _voice_of: Array[int] = [-1, -1]
var _voice_t := 0.0
var _light_t := 0.0
var _lit: ShaderMaterial ## of the player: it knows how much light comes back off the ground


static func uses_formula_rivals(world: Node3D, visual: Node3D) -> bool:
	return str(world.get("world_id")) == "circuit" or (visual != null and visual.get_script() != null and str((visual.get_script() as Resource).resource_path).ends_with("formula_visual.gd"))


## Call once it is in the tree. cfg: the world's "race" entry; pace: the vehicle's.
func setup(world: Node3D, route: Line, car: RigidBody3D, visual: Node3D, camera: Camera3D, effects: Node3D, cfg: Dictionary, pace: Dictionary, level: int, tier: int, loop: AudioStream) -> void:
	var formula_grid := uses_formula_rivals(world, visual)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	line = route
	_car = car
	var lit: Variant = visual.get("_m_paint") if "_m_paint" in visual else (visual.get("_m_dirty") as Array)[0] if "_m_dirty" in visual else null
	_lit = lit if lit is ShaderMaterial and (lit as ShaderMaterial).get_shader_parameter(&"ground_light") is Vector3 else null
	_camera = camera
	_ground = effects
	line.set_pace(pace)
	var one: float = line.lap_time() / (SKILL[level] * 0.96)
	laps = int(cfg.get("laps", clampi(roundi(AIM / one), 1, 3)))
	goal = laps * line.length
	var spawn: float = world.track_position(world.spawn_transform().origin).s
	start_s = float(cfg.line) if cfg.has("line") else line.start_near(spawn, 240.0, 60.0, 110.0)
	_wait = WAIT[level]
	_chase = CHASE[level]
	_two_wheels = car.has_signal("fell")
	_full = Vector2(float(visual.dims.get("length", 4.5)), float(visual.dims.get("width", 1.9))) * 0.5
	_iy = maxf(car.inertia.y, 300.0)
	_ray.enabled = false
	_ray.collision_mask = 1
	_ray.target_position = Vector3(0.0, -4.0, 0.0)
	_ray.add_exception(car)
	add_child(_ray)
	add_child(_dust)
	_dust.setup(effects, tier)
	var n: int = RIVALS[tier]
	_owed.resize(n)
	var order := range(n)
	order.shuffle()
	for i in n:
		var d := Driver.new()
		var k: int = order[i]
		d.id = i
		d.name = NAMES[i]
		d.line = line
		d.top = float(pace.top)
		d.acc = float(pace.acc) * lerpf(0.94, 1.04, randf())
		d.brake = float(pace.brake)
		d.skill = SKILL[level] * SPREAD[k * 4 / maxi(n - 1, 1)]
		d.pace = d.skill
		d.temper = randf_range(0.15, 0.95)
		d.react = randf_range(0.12, 0.55)
		d.wait = d.react
		if formula_grid:
			d.hub_r = 0.36
			d.half_l = 2.56
			d.half_w = 1.00
			d.mass = 798.0
		d.body = (load(FORMULA_RIVAL if formula_grid else RIVAL) as PackedScene).instantiate() as Node3D
		add_child(d.body)
		d.body.set_look(i)
		d.body.set_quality(tier)
		d.body.set_headlights(world.is_dark())
		_box(d, i)
		d.settle(_ray)
		d.on_grid()
		d.pose(1.0, 0.0)
		rivals.append(d)
	me.line = line
	me.name = "You"
	me.mass = car.mass
	_box(me, n)
	everyone.assign(rivals)
	everyone.append(me)
	place = n + 1
	for i in 2:
		var p := AudioStreamPlayer3D.new()
		p.stream = loop
		p.bus = &"Engine"
		p.unit_size = 7.0
		p.max_db = -3.0
		p.max_distance = 110.0
		p.volume_db = -50.0
		add_child(p)
		_voices.append(p)
	if cfg.get("arch", true):
		_build_arch()


func set_tier(t: int) -> void:
	for d in rivals:
		d.body.set_quality(t)


func set_dirt_color(c: Color) -> void:
	for d in rivals:
		d.body.set_dirt_color(c)


## Two columns, everybody half a row behind the one before.
func _box(d: Driver, slot: int) -> void:
	var back := 5.0 + slot * ROW + (maxf(_full.x - 2.5, 0.0) if d == me else 0.0)
	var i := posmod(int((start_s - back) / line.step), line.n)
	var side := minf(line.half[i] * 0.5, line.half[i] - 1.35)
	d.put(start_s - back, -side if slot % 2 == 0 else side, 0.0)
	d.prog = -back


func grid_transform() -> Transform3D:
	var x := line.place(me.s, me.lat)
	return x.translated(x.basis.y * 0.05)


func go() -> void:
	running = true
	for d in rivals:
		d.going = true
	for i in 2:
		_voices[i].play(i * 0.37)


## After a jump of the player's vehicle, to where it now stands.
func player_moved(s: float) -> void:
	me.s = s
	_soft = 1.5
	cut = false


## One physics tick, before the car takes its own. at: track_position() of the player.
func step(dt: float, at: Dictionary) -> void:
	if not running:
		return
	var t0 := Time.get_ticks_usec()
	clock += dt
	_follow_player(at, dt)
	var n := rivals.size()
	_turn = (_turn + 1) % (n + 1)
	if _turn < n:
		var d := rivals[_turn]
		d.think(everyone, dt * (n + 1), d.prog - me.prog, (_wait if d.prog > me.prog else _chase) if clock > 8.0 and not me.finished else 0.0)
		if d.stuck > 3.5 and not d.finished:
			_recover(d)
	else:
		_rank()
	for d in rivals:
		d.step(dt)
		d.feel(_ray)
		if not d.finished and d.prog >= goal:
			d.finished = true
			d.time = clock - (d.prog - goal) / maxf(d.v, 1.0)
	_keep_apart()
	_touch_player(dt)
	if not me.finished and me.prog >= goal:
		me.finished = true
		me.time = clock - (me.prog - goal) / maxf(me.v, 1.0)
		_rank()
		finished.emit()
	cost_ticks += Time.get_ticks_usec() - t0


func _follow_player(at: Dictionary, dt: float) -> void:
	var s: float = at.s
	var beside: float = absf(at.lateral) - float(at.width) * 0.5
	var ds := wrapf(s - me.s, -line.length * 0.5, line.length * 0.5)
	cut = false
	me.lat = at.lateral
	if absf(ds) > maxf(10.0, _car.speed * dt * 40.0) or beside > 30.0:
		# Somewhere else on the route all at once: over the open land. A little is fine, more has to be driven.
		if beside < 1.5:
			cut = ds > REJOIN
			if not cut:
				me.s = s
				me.prog += ds
	else:
		me.s = s
		me.prog += ds
	var i := int(me.s / line.step) % line.n
	var d := line.dir[i]
	var v := _car.linear_velocity
	me.v = maxf(v.x * d.x + v.z * d.y, 0.0)
	var f := -_car.global_basis.z
	var c := absf(f.x * d.x + f.z * d.y)
	var q := sqrt(maxf(1.0 - c * c, 0.0))
	me.half_l = _full.x * c + _full.y * q
	me.half_w = _full.x * q + _full.y * c


## Lap the player is in, 1..laps.
func lap() -> int:
	return clampi(int(maxf(me.prog, 0.0) / line.length) + 1, 1, laps)


func _before(a: Driver, b: Driver) -> bool:
	if a.finished != b.finished:
		return a.finished
	return a.time < b.time if a.finished else a.prog > b.prog


func _rank() -> void:
	var p := 1
	var up := INF
	var down := INF
	for d in rivals:
		var gap := absf(d.prog - me.prog)
		if _before(d, me):
			p += 1
			up = minf(up, gap)
		else:
			down = minf(down, gap)
	place = p
	var v := maxf(me.v, 10.0)
	ahead = up / v if up < INF else -1.0
	behind = down / v if down < INF else -1.0


## Where the rivals are on the map.
func spots() -> PackedVector2Array:
	var out := PackedVector2Array()
	for d in rivals:
		out.append(Vector2(d.body.global_position.x, d.body.global_position.z))
	return out


## Everybody in order: {place, name, you, time, gap}. Those still driving get the time their pace leads to.
func results() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in everyone:
		var t := d.time if d.finished else clock + line.time_for(d.s, goal - d.prog) / maxf(d.pace, 0.3)
		out.append({"name": d.name, "you": d == me, "time": t, "done": d.finished, "look": d.id})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.done if a.done != b.done else a.time < b.time)
	for i in out.size():
		out[i].place = i + 1
		out[i].time = maxf(out[i].time, out[i - 1].time + 0.05) if i > 0 else out[i].time
		out[i].gap = out[i].time - out[0].time
	return out


# --- contact ---------------------------------------------------------------------------------------------

func _keep_apart() -> void:
	var n := rivals.size()
	const LONG := Driver.HALF_L * 2.0 - 0.2
	const WIDE := Driver.HALF_W * 2.0 - 0.05
	for i in n:
		var a := rivals[i]
		for j in range(i + 1, n):
			var b := rivals[j]
			var gap := b.s - a.s
			if gap > line.length * 0.5:
				gap -= line.length
			elif gap < -line.length * 0.5:
				gap += line.length
			var side := b.lat - a.lat
			var pl := LONG - absf(gap)
			var pw := WIDE - absf(side)
			if pl <= 0.0 or pw <= 0.0:
				continue
			if pw < pl:
				var way := signf(side) if side != 0.0 else 1.0
				a.move_side(-way * pw * 0.2)
				b.move_side(way * pw * 0.2)
				a.vl -= way * 0.15
				b.vl += way * 0.15
			else:
				var rear := a if gap > 0.0 else b
				var front := b if gap > 0.0 else a
				rear.move_along(-pl * 0.2)
				if rear.v > front.v:
					var m := (rear.v + front.v) * 0.5
					rear.v = maxf(m - 0.3, 0.0)
					front.v = m


func _touch_player(dt: float) -> void:
	_cool -= dt
	_soft -= dt
	var touching := false
	var p3 := _car.global_position
	var p := Vector2(p3.x, p3.z)
	var f3 := -_car.global_basis.z
	var f := Vector2(f3.x, f3.z).normalized()
	var r := Vector2(-f.y, f.x)
	for o in rivals:
		var gap := absf(o.s - me.s)
		if minf(gap, line.length - gap) > 14.0:
			continue
		var x := line.place(o.s, o.lat)
		var q := Vector2(x.origin.x, x.origin.z)
		var away := p - q
		if away.length_squared() > 100.0 or absf(p3.y - x.origin.y) > 2.2:
			continue
		var road := Vector2(-x.basis.z.x, -x.basis.z.z).normalized()
		var h := o.yaw + o.knock
		var f2 := road.rotated(h)
		var r2 := Vector2(-f2.y, f2.x)
		# Two boxes on the map: the axis along which they overlap least is the way out.
		var pen := INF
		var out := Vector2.ZERO
		for k in 4:
			var a := f if k == 0 else r if k == 1 else f2 if k == 2 else r2
			var d := away.dot(a)
			var over := _full.x * absf(f.dot(a)) + _full.y * absf(r.dot(a)) + o.half_l * absf(f2.dot(a)) + o.half_w * absf(r2.dot(a)) - absf(d)
			if over < pen:
				pen = over
				out = a if d >= 0.0 else -a
			if over <= 0.0:
				break
		if pen <= 0.0:
			continue
		touching = true
		if _soft > 0.0:
			continue
		_push(o, out, pen, away, road, f, r, dt)
	if touching:
		if _soft > 0.0:
			_soft = maxf(_soft, 0.1) # still inside each other: not solid before they have parted
		_wedged = _wedged + dt if _car.speed < 2.0 else 0.0
		if _wedged > 1.5:
			_soft = 1.5
			_wedged = 0.0
	else:
		_wedged = maxf(_wedged - dt, 0.0)


func _push(o: Driver, out: Vector2, pen: float, away: Vector2, road: Vector2, f: Vector2, r: Vector2, dt: float) -> void:
	var side := Vector2(-road.y, road.x)
	var v3 := _car.linear_velocity
	var v := Vector2(v3.x, v3.z)
	var ov := road * o.v + side * clampf((o.lat - o._lat0) / dt, -8.0, 8.0)
	var closing := (v - ov).dot(out)
	var m := _car.mass
	# Where they touch: the point of the player's box closest to the rival.
	var arm := f * clampf(-away.dot(f), -_full.x, _full.x) + r * clampf(-away.dot(r), -_full.y, _full.y)
	if closing < 0.0:
		var j := -1.12 * closing / (1.0 / m + 1.0 / o.mass)
		var mine := minf(j / m, MAX_KICK)
		var theirs := minf(j / o.mass, 10.0)
		var hit := out * mine
		_car.apply_central_impulse(Vector3(hit.x, 0.0, hit.y) * m)
		if not _two_wheels:
			var twist := clampf((arm.y * hit.x - arm.x * hit.y) * m * 0.35 / _iy, -0.5, 0.5)
			_car.apply_torque_impulse(Vector3(0.0, twist * _iy, 0.0))
		var across := -theirs * out.dot(side)
		o.shove(-theirs * out.dot(road), across, across * clampf((away + arm).dot(road), -2.0, 2.0) * 0.45)
		# A bus hardly notices, but the crunch is still there to be heard.
		var felt := maxf(mine, theirs * 0.4)
		if felt > 0.7 and _cool <= 0.0:
			_cool = 0.15
			var at := Vector3(arm.x, 0.6, arm.y) + _car.global_position
			_car.emit_signal(&"impact", felt, at)
	# What still overlaps: the rival gives way, and the player only as far as the rival cannot.
	var give := pen * 0.4
	var s_part := out.dot(side)
	var r_part := out.dot(road)
	var moved := absf(o.move_side(-give * s_part)) * absf(s_part)
	o.move_along(-give * r_part)
	moved += give * r_part * r_part
	if give - moved > 0.004 and closing < 0.8:
		var nudge := out * (minf((give - moved) * 8.0, 0.25) * m)
		_car.apply_central_impulse(Vector3(nudge.x, 0.0, nudge.y))


# --- getting going again ---------------------------------------------------------------------------------

func _seen(p: Vector3) -> bool:
	return _camera.global_position.distance_squared_to(p) < 90000.0 and _camera.is_position_in_frustum(p)


## A rival that cannot get on is moved a little way up the road, if the player sees neither end of the move.
func _recover(d: Driver) -> void:
	if _seen(d.body.global_position):
		return
	for k in range(1, 9):
		var at := fposmod(d.s + k * 12.0, line.length)
		var free := not _seen(line.place(at, 0.0).origin)
		for o in everyone:
			var gap := absf(o.s - at)
			if o != d and minf(gap, line.length - gap) < 12.0:
				free = false
		if free:
			d.put(at, line.off[int(at / line.step) % line.n], line.speed[int(at / line.step) % line.n] * 0.5)
			d.prog += k * 12.0
			d.settle(_ray)
			return


# --- what is seen and heard ------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if line == null:
		return
	var t0 := Time.get_ticks_usec()
	var k := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	_light_t -= dt
	var light := _light_t <= 0.0
	if light:
		_light_t = 0.4
	for d in rivals:
		d.pose(k, dt)
		if light:
			_shade(d)
		if running:
			_throw_dust(d, dt)
	if running:
		_sound(dt)
	cost_frames += Time.get_ticks_usec() - t0


## Slow things: brake lamps and dirt.
func _shade(d: Driver) -> void:
	var far := _camera.global_position.distance_squared_to(d.body.global_position)
	d.near = far < 45.0 * 45.0
	d.body.visible = far < 600.0 * 600.0
	d.body.set_brake(1.0 if d.braking or not running else 0.0)
	d.body.set_dirt(0.15 + clampf(clock / 400.0, 0.0, 0.45))
	if _lit:
		var g: Vector3 = _lit.get_shader_parameter(&"ground_light")
		d.body.set_ground_light(Color(g.x, g.y, g.z) / 0.17)


func _throw_dust(d: Driver, dt: float) -> void:
	var loose := d.surface >= 2 and d.surface <= 4
	var edge := absf(d.lat) + Driver.TRACK - line.half[int(d.s / line.step) % line.n]
	var rate := 0.0
	if d.v > 6.0:
		rate = 7.0 if loose or edge > -0.35 else 5.0 if absf(d._ay) > 5.5 else 0.0
	_owed[d.id] += rate * dt * clampf(d.v / 20.0, 0.3, 1.2)
	if _owed[d.id] < 1.0:
		return
	_owed[d.id] = 0.0
	var x := d.body.global_transform
	var c: Color = _ground.dust_color(d.surface if loose else 2)
	c.a = (0.42 if loose else 0.26) * clampf(d.v / 26.0, 0.3, 1.0)
	_dust.puff(x * Vector3(Driver.TRACK * (1.0 if d.lat > 0.0 else -1.0), 0.15, Driver.AXLE + 0.2), -x.basis.z * d.v * 0.45 + Vector3(randf_range(-0.8, 0.8), 0.7, randf_range(-0.8, 0.8)), c)


## The two nearest rivals have a voice each.
func _sound(dt: float) -> void:
	_voice_t -= dt
	var ear := _camera.global_position
	if _voice_t <= 0.0:
		_voice_t = 0.25
		var a := -1
		var b := -1
		var da := INF
		var db := INF
		for i in rivals.size():
			var q := ear.distance_squared_to(rivals[i].body.global_position)
			if q < da:
				b = a
				db = da
				a = i
				da = q
			elif q < db:
				b = i
				db = q
		# A voice stays with its rival as long as that one is among the two.
		if _voice_of[0] != a and _voice_of[0] != b:
			_voice_of[0] = b if _voice_of[1] == a else a
			_voices[0].volume_db = -50.0
		var other := b if _voice_of[0] == a else a
		if _voice_of[1] != other:
			_voice_of[1] = other
			_voices[1].volume_db = -50.0
	for i in 2:
		if _voice_of[i] < 0:
			continue
		var d := rivals[_voice_of[i]]
		var p := _voices[i]
		p.global_position = d.body.global_position
		# Five gears over the speed range, revs falling back at each change.
		var g := d.v / d.top * 5.0
		var in_gear := g - floorf(g) if g > 1.0 else g
		var rpm := 2300.0 + 2500.0 * in_gear + 60.0 * d.id if g > 1.0 else 1300.0 + 3300.0 * in_gear
		p.pitch_scale = lerpf(p.pitch_scale, rpm / 3000.0, minf(dt * 12.0, 1.0))
		p.volume_db = lerpf(p.volume_db, -11.0 if d.braking else -5.0, minf(dt * 5.0, 1.0))


# --- the line --------------------------------------------------------------------------------------------

const ARCH_SHADER := """
shader_type spatial;
render_mode cull_disabled;
void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// The squares on the road are pulled towards the eye, so that they never flicker with it.
	POSITION = PROJECTION_MATRIX * vec4(v.xyz * mix(1.0, 0.9965, UV.x), 1.0);
}
void fragment() {
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL; // both sides carry their own
	ALBEDO = COLOR.rgb * COLOR.rgb;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
}
"""


## Start and finish: squares across the road and a banner over it, one mesh.
func _build_arch() -> void:
	var x := line.place(start_s, 0.0)
	var i := int(start_s / line.step) % line.n
	var w := line.half[i]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ink := Color(0.10, 0.10, 0.11)
	var white := Color(0.93, 0.92, 0.88)
	var cols := 12
	for row in 3:
		for c in cols:
			var a := -w + 2.0 * w * c / cols
			var b := -w + 2.0 * w * (c + 1) / cols
			_quad(st, x * Vector3(a, 0.025, -0.6 * row), x * Vector3(b, 0.025, -0.6 * row), x * Vector3(b, 0.025, -0.6 * (row + 1)), x * Vector3(a, 0.025, -0.6 * (row + 1)), x.basis.y, white if (row + c) % 2 == 0 else ink, 1.0)
	# Upright whatever the road does.
	var side := Vector3(x.basis.x.x, 0.0, x.basis.x.z).normalized()
	var along := Vector3(-side.z, 0.0, side.x)
	var out := w + 1.0
	var high := 5.4
	for q: float in [-1.0, 1.0]:
		var foot := x * Vector3(q * out, 0.0, 0.0) + Vector3.DOWN * 1.2
		for k in 4:
			var u := side.rotated(Vector3.UP, k * PI * 0.5) * 0.11
			var t := along.rotated(Vector3.UP, k * PI * 0.5) * 0.11
			_quad(st, foot + u - t, foot + u + t, foot + u + t + Vector3.UP * (high + 2.6), foot + u - t + Vector3.UP * (high + 2.6), u.normalized(), Color(0.85, 0.65, 0.12), 0.0)
	cols = 24
	for face: float in [-1.0, 1.0]:
		for row in 2:
			for c in cols:
				var a := side * (-out + 2.0 * out * c / cols) + Vector3.UP * (high + 0.45 * row) + along * face * 0.06
				var b := a + side * (2.0 * out / cols)
				_quad(st, x.origin + a, x.origin + b, x.origin + b + Vector3.UP * 0.45, x.origin + a + Vector3.UP * 0.45, along * face, white if (row + c) % 2 == 0 else ink, 0.0)
	var arch := MeshInstance3D.new()
	arch.name = "Arch"
	arch.mesh = st.commit()
	var sh := Shader.new()
	sh.code = ARCH_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	arch.material_override = m
	arch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(arch)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color, flat: float) -> void:
	for p: Vector3 in [a, b, c, a, c, d]:
		st.set_color(col)
		st.set_uv(Vector2(flat, 0.0))
		st.set_normal(n)
		st.add_vertex(p)
