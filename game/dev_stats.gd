extends Node
## Debug builds only: prints load stages and, every 2 s, real frame timing to the log. Never added in release builds.

var car: RigidBody3D
var _t0 := Time.get_ticks_msec()
var _last := _t0
var _sum := 0.0
var _n := 0
var _worst := 0.0
var _slow := 0
var _real_worst := 0.0 ## the same by the clock: the engine evens out the time it hands to _process once it has learnt the screen's beat
var _real_slow := 0
var _real_off := 0.0 ## how far the time handed out is from the real one, mean

## Set by tools/phone_test.sh through user://autopilot.json: {"quality":0-2,"time":0-3,"camera":0-3,"world":id,"spots":n,"hold":seconds,"from":first spot,
## "race":true to race for "hold" seconds, "at":name of a place to drive straight ahead from it for "hold" seconds,
## "prepare":"start" or "menu","vehicle":id,"nitro":true to hold it whenever there is some,
## "roam":true for the same tour in Free Roam, among the traffic, "journey":id for a bus journey from 100 m before each stop in the first world,
## "cross":exit id ("" = the first open one),"kmh":n,"times":n to drive through that exit and back instead of the tour}
var _auto := {}
var _spot := -1
var _spot_t := 0.0
var _menu_t := 0.0
var _m: Node

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_m = get_parent()
	var order := ""
	for arg in OS.get_cmdline_user_args(): # on a computer: godot -- 'autopilot={...}'
		if arg.begins_with("autopilot="):
			order = arg.trim_prefix("autopilot=")
	if order.is_empty() and FileAccess.file_exists("user://autopilot.json"):
		order = FileAccess.get_file_as_string("user://autopilot.json")
	if not order.is_empty():
		var j: Variant = JSON.parse_string(order)
		if j is Dictionary:
			_auto = j
			Settings.use_profile("auto")
			Settings.set_value("fps", int(_auto.get("fps", 60)))
			for k: String in ["quality", "time", "camera", "paint"]:
				Settings.set_value(k, int(_auto.get(k, 0)))
			Settings.set_value("show_fps", true)
			Settings.set_value("prepare", str(_auto.get("prepare", "start")))
			if _auto.has("vehicle"):
				Settings.set_value("vehicle", str(_auto.vehicle))
			var id := str(_auto.get("world", "coast"))
			Settings.set_value("world", id)
			Settings.set_time_of(id, int(_auto.get("time", 0)))
			if _auto.has("steps"):
				_steps.call_deferred()
			elif _auto.has("cross"):
				_cross.call_deferred()

# --- through an exit into the next world ---

var _out := {} ## the exit being driven through
var _way := 0 ## 1 towards the line, -1 out of the tunnel, 0 stand
var _kmh := 120.0
var _peak := 0.0 ## longest frame since _peak was cleared, ms
var _peak_at := 0
var _nitro := false
var _wet := 0 ## physics ticks in water

## App memory in MB: what the engine counts itself (code, textures, buffers), and what the system sees where it tells.
func _memory() -> String:
	var mb := 1.0 / 1048576.0
	var out := "mem %.0f tex %.0f buf %.0f MB" % [OS.get_static_memory_usage() * mb, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) * mb, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) * mb]
	var f := FileAccess.open("/proc/self/statm", FileAccess.READ)
	if f:
		out += " rss %.0f MB" % (f.get_line().get_slice(" ", 1).to_int() * 4096.0 * mb)
	return out

## Point on the way out: s metres from the tunnel mouth, negative on the exit road, on the side one drives on.
func _way_out(s: float, lat: float) -> Vector3:
	var w: Node3D = _m.world
	if s >= 0.0:
		return (_out.portal as Transform3D) * (w.Link.at(s) as Transform3D) * Vector3(lat, 0.0, 0.0)
	var ed: Dictionary = w._d.edges[_out.edge]
	var p: PackedVector3Array = ed.p
	var u := clampf((ed.L + s) / (ed.L / (p.size() - 1)), 0.0, p.size() - 1.001)
	var i := int(u)
	var t := p[i + 1] - p[i]
	return p[i].lerp(p[i + 1], u - i) + Vector3(-t.z, 0.0, t.x).normalized() * lat

func _drive_out() -> void:
	var v: float = car.get("speed")
	var s: float = _m.world.Link.SWAP - _m.world.exit_distance(car.global_position)
	var l := car.global_transform.affine_inverse() * _way_out(s + _way * (5.0 + v * 0.4), 2.0 * _way)
	car.set("steer", clampf(atan2(l.x, -l.z) * 2.0, -1.0, 1.0))
	car.set("throttle", clampf((_kmh / 3.6 - v) * 0.5 + 0.15, 0.0, 1.0) if _way != 0 else 0.0)
	car.set("brake", 0.0)
	car.set("handbrake", 0.0 if _way != 0 else 1.0)

func _cross() -> void:
	while _m.state != 1:
		await get_tree().process_frame
	_kmh = float(_auto.get("kmh", 120.0))
	await _m.start_drive("free")
	_m.input.active = false
	var x: Node = _m.crossing
	var id := str(_auto.cross)
	for i in int(_auto.get("times", 2)):
		var found := false
		for e: Dictionary in _m.world.exits():
			if e.available and (id == "" or e.id == id):
				_out = e
				found = true
				break
		if not found:
			print("CROSS no open exit \"%s\" in %s" % [id, _m.world_id])
			break
		id = _out.to_exit
		var from: String = _m.world_id
		var s0: float = maxf(_m.world.Link.SWAP - float(_out.approach_distance) - 40.0, 4.0 - float(_m.world._d.edges[_out.edge].L))
		var p := _way_out(s0, 2.0)
		_way = 0
		_m._put_car(Transform3D(Basis.looking_at(_way_out(s0 + 2.0, 2.0) - p), p + Vector3.UP * 0.1))
		await get_tree().create_timer(3.0).timeout # let the picture settle
		var mem0 := _memory()
		_peak = 0.0
		await get_tree().create_timer(2.0).timeout
		print("CROSS %d %s -> %s %s before: worst frame %.1f ms, %s" % [i, from, _out.to, _m.vehicle.id, _peak, mem0])
		_way = 1
		while x.phase == 0:
			await get_tree().process_frame
		_peak = 0.0
		var stage: int = x.phase
		var n: int = x.count
		while x.count == n:
			if x.phase != stage:
				print("CROSS %d %s: worst frame %.1f ms" % [i, ["-", "building", "opening", "warming", "ready", "failed"][stage], _peak])
				if x.phase == 4:
					print("CROSS %d loaded in %d ms, longest slice %.1f ms, %.0f m left, both worlds: %s" % [i, x.load_ms, x.worst_slice, _m.world.exit_distance(car.global_position), _memory()])
				stage = x.phase
				_peak = 0.0
			await get_tree().process_frame
		_way = -1
		_out = _m.world.exit_by_id(id)
		print("CROSS %d ready until the line: worst frame %.1f ms" % [i, _peak])
		_peak = 0.0
		await get_tree().create_timer(0.5).timeout
		print("CROSS %d changed to %s at %.0f km/h: worst frame of the next 0.5 s %.1f ms" % [i, _m.world_id, car.linear_velocity.length() * 3.6, _peak])
		_peak = 0.0
		while x.busy():
			await get_tree().process_frame
		await get_tree().create_timer(1.0).timeout
		print("CROSS %d old world gone: worst frame %.1f ms, %s" % [i, _peak, _memory()])
		_peak = 0.0
		while _m.world.exit_distance(car.global_position) < _m.world.Link.SWAP + 20.0:
			await get_tree().process_frame
		print("CROSS %d out in the open: worst frame %.1f ms" % [i, _peak])
	_way = 0
	print("TOUR DONE")
	if not OS.has_feature("mobile"):
		get_tree().quit()

## {"steps":[{"world":id,"paint":n,"time":n,"glow":bool,"msaa":n,"car":bool,"only":"name part","drive":bool}],"hold":s} walks through the
## menu like a player: switches world, then holds each state long enough for a picture.
func _steps() -> void:
	while _m.state != 1:
		await get_tree().process_frame
	var n := 0
	for st: Dictionary in _auto.steps:
		if st.has("world") and _m.world_id != str(st.world):
			await _m.switch_world(str(st.world))
			while _m.state != 1:
				await get_tree().process_frame
		if st.has("quality"): Settings.set_value("quality", int(st.quality))
		if st.has("paint"): _m.visual.set_paint(int(st.paint))
		if st.has("time"): _m._set_time(int(st.time))
		if st.has("glow"): _m.world.env.glow_enabled = st.glow
		if st.has("msaa"): get_viewport().msaa_3d = int(st.msaa) as Viewport.MSAA
		if st.has("car"): _m.visual.visible = st.car
		for c in _m.world.get_children():
			if c is Node3D and st.has("hide"): (c as Node3D).visible = not (str(st.hide) == "all" or str(c.name).containsn(str(st.hide)))
		if st.get("drive", false): await _m.start_drive("free")
		await get_tree().create_timer(1.0).timeout
		print("STEP %d %s %s" % [n, _m.world_id, st])
		await get_tree().create_timer(float(_auto.get("hold", 3.0))).timeout
		if st.get("drive", false): _m.to_menu()
		n += 1
	print("TOUR DONE")

func _tour(dt: float) -> void:
	if _auto.get("learn", false): # to compare: the engine learns the screen's beat while loading too, as it does by itself
		OS.delta_smoothing = true
	if _m.state == 1:
		_menu_t += dt
		if _menu_t < float(_auto.get("menu", 0.0)): # seconds to stay in the menu first
			return
		# The spots are along the main route, which Free Roam does not follow.
		if _auto.get("race", false):
			await _m.start_drive("race")
		elif _auto.has("journey"):
			await _m.start_journey(str(_auto.journey), true)
		elif _auto.has("at"):
			await _m.start_drive("free")
			for pl: Dictionary in _m.world.places():
				if pl.name == _auto.at:
					_m._put_car(pl.transform)
		else:
			await _m.start_drive("trial" if _m.world.has_method("is_open") and not _auto.get("roam", false) else "free")
	if _m.state != 3:
		return
	_m.input.active = false
	_spot_t -= dt
	if _auto.has("journey"):
		_journey()
		return
	if _auto.get("race", false) or _auto.has("at"):
		if _spot < 0:
			_spot = 0
			_spot_t = float(_auto.get("hold", 20.0))
			print("SPOT 0 ", "race" if _auto.get("race", false) else _auto.at)
		elif _spot_t <= 0.0:
			print("WATER %d ticks" % _wet if _auto.has("at") else "PLACE %d" % _m.race.place)
			print("TOUR DONE")
			_auto = {}
		return
	if _auto.get("noui", false): # what the display and controls cost: compare a run with and without
		_m.hud.visible = false
		_m.touch.visible = false
	var spots := int(_auto.get("spots", 8))
	if spots > 0 and _spot_t <= 0.0:
		_spot += 1
		_spot_t = float(_auto.get("hold", 8.0))
		if _spot >= spots:
			print("TOUR DONE")
			_auto = {}
			return
		var s: float = _m.world.track_length * ((_spot + int(_auto.get("from", 0))) % spots) / spots
		print("SPOT %d s=%.0f" % [_spot, s])
		if _spot > 0 or _auto.has("from"):
			car.call("reset_to", _m.world.respawn_transform(s))
			_m._s = s

## From stop to stop: put down on the road before the next one, the rest is driven.
func _journey() -> void:
	var j: RefCounted = _m.journey
	if j == null or j.over or str(j.goal().get("world", "")) != _m.world_id or _spot_t < -90.0:
		print("TOUR DONE")
		_auto = {}
		return
	if j.at != _spot and _spot_t <= 0.0 and j.spot_on:
		if _spot_t > -4.0 and _spot >= 0: # those who got off walk away first
			return
		_spot = j.at
		_spot_t = 0.0
		for p: Dictionary in _m._places:
			if p.name == j.goal().place:
				var back: Dictionary = _m.world.nearest_road((p.transform as Transform3D).origin + (p.transform as Transform3D).basis.z * 100.0)
				_m._put_car(_m.world.road_transform(back.pos, (p.transform as Transform3D).origin - back.pos))
		print("SPOT %d %s, %d wait, %d others on the road" % [_spot, j.goal().place, j.exchange().y, _m.traffic.rides.size()])

func _drive_bus() -> void:
	var j: RefCounted = _m.journey
	if j == null:
		return
	var v: float = car.get("speed")
	var f := -car.global_basis.z
	var x: Transform3D = _m.world.road_transform(car.global_position + f * (7.0 + v * 0.6), f)
	var l := car.global_transform.affine_inverse() * x.origin
	car.set("steer", clampf(atan2(l.x, -l.z) * 2.2, -1.0, 1.0))
	var d := car.global_position.distance_to(j.spot_3d)
	var want := 11.0 if j.at != _spot else 0.0 if d < 3.0 or (j.spot_3d - car.global_position).dot(f) < 0.0 else minf(11.0, sqrt(2.6 * d))
	car.set("throttle", clampf((want - v) * 0.4, 0.0, 0.8))
	car.set("brake", clampf((v - want) * 0.35, 0.0, 0.7) if v > 0.3 else 0.0)
	car.set("handbrake", 1.0 if want == 0.0 and v < 1.0 else 0.0)

func _heat() -> String:
	var p: Object = _m.quality._power if _m and _m.quality else null
	return "%s/%.2f" % [p.getCurrentThermalStatus(), p.getThermalHeadroom(5)] if p else "-"

func _physics_process(_dt: float) -> void:
	if car == null or _auto.is_empty() or _auto.has("steps") or _m.state != 3:
		return
	if _auto.get("nitro", false):
		var level: float = car.get("nitro_level")
		_nitro = level > (0.02 if _nitro else 0.25)
		car.set("nitro", _nitro)
	if _auto.has("cross"):
		if not _out.is_empty():
			_drive_out()
		return
	# Same simple driver as tests/game_lap.gd.
	var v: float = car.get("speed")
	if _auto.has("at"):
		car.set("steer", 0.0)
		car.set("throttle", 0.7 if v < 14.0 else 0.0)
		_wet += int(_m.world.water_depth(car.global_position) > 0.0)
		return
	if _auto.has("journey"):
		_drive_bus()
		return
	var s: float = _m._s
	if _auto.get("roam", false):
		s = _m.world.track_position(car.global_position, s).s
		_m._s = s
	var l: Vector3 = car.global_transform.affine_inverse() * (_m.world.respawn_transform(s + 6.0 + v * 0.45) as Transform3D).origin
	car.set("steer", clampf(atan2(l.x, -l.z) * 3.2, -1.0, 1.0))
	var limit := 60.0
	var d := 0.0
	while d < 15.0 + v * v / 11.0:
		var a: Vector3 = -(_m.world.respawn_transform(s + d) as Transform3D).basis.z
		var b: Vector3 = -(_m.world.respawn_transform(s + d + 12.0) as Transform3D).basis.z
		var k := absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))) / 12.0
		limit = minf(limit, sqrt(6.0 / maxf(k, 0.0015) + 11.0 * maxf(d - 6.0, 0.0)))
		d += 8.0
	for r: Object in _m.traffic.rides: # behind the others
		var o: Vector3 = car.global_transform.affine_inverse() * r.pos
		if absf(o.x) < 1.8 and o.z < 0.0 and o.z > -10.0 - v * v / 9.0:
			limit = minf(limit, r.v + maxf(-o.z - 8.0, 0.0) * 0.4)
	car.set("throttle", clampf((limit - v) * 0.4, 0.0, 1.0))
	car.set("brake", clampf((v - limit) * 0.35, 0.0, 1.0))

func mark(stage: String) -> void:
	var now := Time.get_ticks_msec()
	print("STAGE %-10s +%d ms (total %d)" % [stage, now - _last, now - _t0])
	_last = now

func _process(dt: float) -> void:
	if car == null:
		return
	var now := Time.get_ticks_usec()
	_peak = maxf(_peak, (now - _peak_at) / 1000.0)
	if now - _peak_at > 60000 and _peak_at > 0 and _m.state == 3:
		print("SLOW %.0f ms at %s in %s, tunnel %.2f, crossing phase %d" % [(now - _peak_at) / 1000.0, car.global_position.snapped(Vector3.ONE), _m.world_id, 1.0 - _m._open, _m.crossing.phase])
	if _peak_at > 0:
		var real := (now - _peak_at) / 1000.0
		_real_worst = maxf(_real_worst, real)
		_real_slow += int(real > 25.0)
		_real_off += absf(real - dt * 1000.0)
	_peak_at = now
	if not _auto.is_empty() and not _auto.has("steps") and not _auto.has("cross"):
		_tour(dt)
	_sum += dt
	_n += 1
	_worst = maxf(_worst, dt)
	if dt > 0.025:
		_slow += 1
	if _sum < 2.0:
		return
	print("STATS cap %d fps %.1f worst %.1f ms slow %d tier %d scale %.2f heat %s draws %d tris %d cpu %.1f phys %.2f v %.0f gear %d pos %s real worst %.1f slow %d off %.2f" % [
		Engine.max_fps, _n / _sum, _worst * 1000.0, _slow, Settings.tier, get_viewport().scaling_3d_scale, _heat(),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		car.linear_velocity.length() * 3.6, int(car.get("gear")), car.global_position.snapped(Vector3.ONE), _real_worst, _real_slow, _real_off / _n])
	_real_worst = 0.0
	_real_slow = 0
	_real_off = 0.0
	_sum = 0.0
	_n = 0
	_worst = 0.0
	_slow = 0
