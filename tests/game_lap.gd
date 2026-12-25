extends SceneTree
## A robot drives one full lap of the real circuit at 4x speed: lap timing, sectors, ghost and camera on real data.
## godot --headless -s tests/game_lap.gd     exit code 1 when no valid lap is set
var main: Node
var car: RigidBody3D
var world: Node3D
var L := 0.0
var cam_low := 1e9
var cam_blocked := 0
var frames := 0
var top := 0.0
var _said := -100.0
var _log := 0.0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var st := root.get_node("Settings")
	st.use_profile("laptest")
	if FileAccess.file_exists("user://best_lap_laptest.dat"):
		DirAccess.remove_absolute("user://best_lap_laptest.dat")
	st.set_value("best_lap", 0.0)
	st.set_value("camera", 0)
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while main.state != 1:
		await process_frame
	car = main.car
	world = main.world
	L = world.track_length
	main.timer.invalidated.connect(func(why: String) -> void: print("  invalidated: ", why, " at s=", snappedf(main._s, 1.0), " t=", snappedf(main.timer.lap_time, 0.1), " v=", snappedf(car.speed, 0.1)))
	main.timer.sector_done.connect(func(i: int, t: float, _d: float) -> void: print("  sector ", i + 1, ": ", snappedf(t, 0.01)))
	main.start_drive("trial")
	while main.state != 3:
		await process_frame
	main.input.active = false
	Engine.max_fps = 0
	Engine.max_physics_steps_per_frame = 32
	Engine.time_scale = 4.0
	if "ignore_grass" in OS.get_cmdline_user_args(): # rules out stray terrain colliders on the road
		for b in world.find_children("*", "StaticBody3D", true, false):
			if b.get_meta("surface", 0) == 3:
				car.add_collision_exception_with(b)
				for r in car.find_children("*", "RayCast3D", true, false):
					(r as RayCast3D).add_exception(b)
	physics_frame.connect(_drive)
	var t0 := Time.get_ticks_msec()
	while main.timer.laps.is_empty() and Time.get_ticks_msec() - t0 < 100000:
		await process_frame
		_watch_camera()
	Engine.time_scale = 1.0
	var ok: bool = main.timer.laps.size() > 0 and main.timer.laps[0].valid
	print("track %.0f m, reached s=%.0f, top %.0f km/h" % [L, main._s, top * 3.6])
	if main.timer.laps.size() > 0:
		print("lap ", main.timer.laps[0], " ghost frames ", main.ghost.playback.size() / 8)
	print("camera: lowest above road/ground %.2f m, blocked frames %d of %d" % [cam_low, cam_blocked, frames])
	print("PASS" if ok else "FAIL: no valid lap")
	quit(0 if ok else 1)

func _drive() -> void:
	var v: float = car.speed
	top = maxf(top, v)
	if main._stuck > 0.0 and main.timer.lap_time > _log + 0.7:
		_log = main.timer.lap_time
		print("  stuck %.1f s=%.0f v=%.1f up=%.2f lateral=%.1f gear=%d thr=%.1f surf=%s y=%.1f" % [main._stuck, main._s, v, car.global_basis.y.y, world.track_position(car.global_position, main._s).lateral, car.gear, car.throttle, car.wheels.map(func(w: RefCounted) -> int: return w.surface), car.global_position.y])
	var s: float = main._s
	var aim: Transform3D = world.respawn_transform(s + 6.0 + v * 0.45)
	var l := car.global_transform.affine_inverse() * aim.origin
	car.steer = clampf(atan2(l.x, -l.z) * 3.2, -1.0, 1.0)
	# slowest speed allowed by the bends within braking distance
	var limit := 60.0
	var d := 0.0
	while d < 15.0 + v * v / 11.0:
		var a: Vector3 = -(world.respawn_transform(s + d) as Transform3D).basis.z
		var b: Vector3 = -(world.respawn_transform(s + d + 12.0) as Transform3D).basis.z
		var k := maxf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)) / 12.0, -Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)) / 12.0)
		limit = minf(limit, sqrt(6.0 / maxf(k, 0.0015) + 2.0 * 5.5 * maxf(d - 6.0, 0.0)))
		d += 8.0
	car.throttle = clampf((limit - v) * 0.4, 0.0, 1.0)
	car.brake = clampf((v - limit) * 0.35, 0.0, 1.0)

func _watch_camera() -> void:
	frames += 1
	var c: Vector3 = main.camera.global_position
	var q := PhysicsRayQueryParameters3D.create(c, c + Vector3.DOWN * 30.0, 1)
	var hit := car.get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		cam_low = minf(cam_low, c.y - hit.position.y)
	q.from = car.global_position + Vector3.UP
	q.to = c
	hit = car.get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		cam_blocked += 1
		if main._s > _said + 60.0:
			_said = main._s
			print("  camera blocked at s=%.0f surface %d, hit %.1f m from the car, camera %.1f m, tunnel %s" % [main._s, hit.collider.get_meta("surface", -1), q.from.distance_to(hit.position), q.from.distance_to(c), world.in_tunnel(car.global_position)])
