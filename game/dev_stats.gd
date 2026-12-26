extends Node
## Debug builds only: prints load stages and, every 2 s, real frame timing to the log. Never added in release builds.

var car: RigidBody3D
var _t0 := Time.get_ticks_msec()
var _last := _t0
var _sum := 0.0
var _n := 0
var _worst := 0.0
var _slow := 0

## Set by tools/phone_test.sh through user://autopilot.json: {"quality":0-2,"time":0-3,"camera":0-3,"world":id,"spots":n,"hold":seconds}
var _auto := {}
var _spot := -1
var _spot_t := 0.0
var _m: Node

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_m = get_parent()
	if FileAccess.file_exists("user://autopilot.json"):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://autopilot.json"))
		if j is Dictionary:
			_auto = j
			Settings.use_profile("auto")
			for k: String in ["quality", "time", "camera", "paint"]:
				Settings.set_value(k, int(_auto.get(k, 0)))
			Settings.set_value("show_fps", true)
			var id := str(_auto.get("world", "coast"))
			Settings.set_value("world", id)
			Settings.set_time_of(id, int(_auto.get("time", 0)))

func _tour(dt: float) -> void:
	if _m.state == 1:
		# The spots are along the main route, which Free Roam does not follow.
		_m.start_drive("trial" if _m.world.has_method("is_open") else "free")
	if _m.state != 3:
		return
	_m.input.active = false
	_spot_t -= dt
	var spots := int(_auto.get("spots", 8))
	if spots > 0 and _spot_t <= 0.0:
		_spot += 1
		_spot_t = float(_auto.get("hold", 8.0))
		if _spot >= spots:
			print("TOUR DONE")
			_auto = {}
			return
		var s: float = _m.world.track_length * _spot / spots
		print("SPOT %d s=%.0f" % [_spot, s])
		if _spot > 0:
			car.call("reset_to", _m.world.respawn_transform(s))
			_m._s = s

func _physics_process(_dt: float) -> void:
	if car == null or _auto.is_empty() or _m.state != 3:
		return
	# Same simple driver as tests/game_lap.gd.
	var v: float = car.get("speed")
	var s: float = _m._s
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
	car.set("throttle", clampf((limit - v) * 0.4, 0.0, 1.0))
	car.set("brake", clampf((v - limit) * 0.35, 0.0, 1.0))

func mark(stage: String) -> void:
	var now := Time.get_ticks_msec()
	print("STAGE %-10s +%d ms (total %d)" % [stage, now - _last, now - _t0])
	_last = now

func _process(dt: float) -> void:
	if car == null:
		return
	if not _auto.is_empty():
		_tour(dt)
	_sum += dt
	_n += 1
	_worst = maxf(_worst, dt)
	if dt > 0.025:
		_slow += 1
	if _sum < 2.0:
		return
	print("STATS fps %.1f worst %.1f ms slow %d tier %d scale %.2f draws %d tris %d cpu %.1f phys %.2f v %.0f gear %d pos %s" % [
		_n / _sum, _worst * 1000.0, _slow, Settings.tier, get_viewport().scaling_3d_scale,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		car.linear_velocity.length() * 3.6, int(car.get("gear")), car.global_position.snapped(Vector3.ONE)])
	_sum = 0.0
	_n = 0
	_worst = 0.0
	_slow = 0
