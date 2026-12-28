extends SceneTree
## Driving from world to world in the real game. Exit code 1 on failure.
## HEAVY_MAX=100 tools/heavy.sh godot --headless --fixed-fps 60 -s res://tests/crossing_test.gd -- parts=drive who=car
## parts: drive (both ways, 40 km/h and 200 or top speed), ten (ten in a row, nothing piles up), back (turning round), late (slow loading),
## leave (pause, reset, travel, menu, Time Trial), missing (no such world). from=<world> exit=<id>: any linked pair, default desert east.
## While a world is being built the test runs in real time, otherwise as fast as it can.

var Crossing: GDScript ## loaded late: it needs the Settings autoload
const DT := 1.0 / 120.0
var a := {"parts": "drive", "who": "car", "from": "desert", "exit": "east", "n": "10"}
var fails := 0
var main: Node
var st: Node
var x: Node
var going := true ## the test's driver holds the wheel
var want_v := 0.0
var into := 1.0 ## 1 = towards the line, -1 = out of the tunnel
var side := 2.0
var real0 := 0
var sim0 := 0.0
var sim := 0.0
var _seen := 0
# watched every tick
var watch := false
var last := {}
var jump := {}

func _initialize() -> void:
	_run.call_deferred()

func ok(cond: bool, what: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + what)
	if not cond:
		fails += 1

func _run() -> void:
	for s in OS.get_cmdline_user_args():
		a[s.get_slice("=", 0)] = s.get_slice("=", 1)
	st = root.get_node("Settings")
	Crossing = load("res://game/crossing.gd")
	st.use_profile("crossingtest")
	for k: Array in [["quality", int(a.get("quality", 1))], ["world", a.from], ["world_loading", ""], ["vehicle", (a.who as String).split(",")[0]], ["auto_gears", true], ["master_vol", 0.0], ["camera", 0], ["paint", 3]]:
		st.set_value(k[0], k[1])
	st.set_time_of(a.from, 1)
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.add_child(main)
	current_scene = main
	while main.state != 1:
		await process_frame
	x = main.crossing
	physics_frame.connect(_tick)
	process_frame.connect(_pace)
	for part in (a.parts as String).split(","):
		print("--- " + part)
		await call("_t_" + part)
	physics_frame.disconnect(_tick)
	process_frame.disconnect(_pace)
	main.queue_free()
	await process_frame
	await process_frame
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)

## Real time while the thread works, so that the load takes as many metres as it would in the game.
func _pace() -> void:
	if x._thread == null:
		real0 = Time.get_ticks_usec()
		sim0 = sim
		return
	var ahead := (sim - sim0) - (Time.get_ticks_usec() - real0) * 1e-6
	if ahead > 0.0 and not paused:
		OS.delay_usec(int(ahead * 1e6))
	elif paused:
		OS.delay_msec(16)

# --- the driver ------------------------------------------------------------------------------------------

func _exit() -> Dictionary:
	return main.world.exits()[main.world.nearest_exit(main.car.global_position)]

## A point on the way out: s < 0 on the exit road, else in the tunnel; lat metres to the right of the way out.
func _at(e: Dictionary, s: float, lat: float) -> Vector3:
	var w: Node3D = main.world
	if s >= 0.0:
		return (e.portal as Transform3D) * w.Link.at(s) * Vector3(lat, 0, 0)
	var ed: Dictionary = w._d.edges[e.edge]
	var p: PackedVector3Array = ed.p
	var ds: float = ed.L / (p.size() - 1)
	var u := clampf((ed.L + s) / ds, 0.0, p.size() - 1.001)
	var i := int(u)
	var t := (p[i + 1] - p[i]).normalized()
	var r := Vector3(-t.z, 0, t.x).normalized()
	var c := p[i].lerp(p[i + 1], u - i) + r * lat
	c.y -= lat * lerpf(ed.bank[i], ed.bank[i + 1], u - i)
	return c

## Metres from the mouth, along the tunnel or, outside, straight.
func _s() -> float:
	return main.world.Link.SWAP - main.world.exit_distance(main.car.global_position)

## Before the car steps: main has priority 0 and the car 10, this signal comes before both, so the inputs are the test's own.
func _tick() -> void:
	sim += DT if not paused else 0.0
	if not going or main.state != 3 or main.world == null:
		return
	main.input.active = false
	var car: RigidBody3D = main.car
	var e := _exit()
	if x.count != _seen: # through the line: from here on it is the way out
		_seen = x.count
		into = -into
	var s := _s()
	var v: float = car.speed
	var lat := side * into
	var aim := _at(e, s + into * (5.0 + v * 0.4), lat)
	var l := car.global_transform.affine_inverse() * aim
	if want_v > 0.0:
		var bike: bool = car.wheels.size() == 2
		var here := car.global_transform.affine_inverse() * _at(e, s, lat)
		car.steer = clampf(atan2(l.x, -l.z) * (2.4 if v < 20.0 else 1.8) + here.x * 0.03, -1.0, 1.0) * (1.4 if bike else 1.0)
		car.throttle = clampf((want_v - v) * 0.5 + 0.15, 0.0, 1.0)
		car.brake = clampf((v - want_v - 1.0) * 0.2, 0.0, 0.6)
		car.handbrake = 0.0
	else:
		car.steer = 0.0
		car.throttle = 0.0
		car.brake = 0.0
		car.handbrake = 1.0
	if watch:
		_compare()

## What the driver would notice: everything as seen from the tunnel, tick by tick, across the change of worlds.
func _compare() -> void:
	var car: RigidBody3D = main.car
	var e := _exit()
	var ln: Node3D = main.world._links[main.world.nearest_exit(car.global_position)]
	var q: Vector3 = ln.where(car.global_position)
	var line: Transform3D = ln.pose(q.x)
	# after the change the way leads out of the new tunnel, so distance and sides are counted the other way round
	var flip := signf((-car.global_basis.z).dot(-line.basis.z))
	var now := {"count": x.count, "world": main.world_id, "d": (q.x - ln.SWAP) * flip, "lat": q.y * flip, "h": q.z, "v": car.speed, "rpm": car.rpm, "gear": car.gear, "g": car.accel_g,
		"yaw": (-car.global_basis.z).dot(-line.basis.z) * flip, "lean": car.global_basis.y.y, "cam": car.global_transform.affine_inverse() * main.camera.global_position, "fov": main.camera.fov,
		"spin": car.wheels[0].omega, "nitro": car.nitro_level, "dirt": main.dirt.value, "bump": car.wheels[0].hub_local.y}
	if not last.is_empty():
		var c := "drive" if x.count == int(last.count) else "swap"
		var o: Dictionary = jump.get_or_add(c, {})
		for k: String in ["lat", "h", "v", "rpm", "yaw", "lean", "fov", "spin", "nitro", "dirt", "bump"]:
			o[k] = maxf(o.get(k, 0.0), absf(float(now[k]) - float(last[k])))
		o["g"] = maxf(o.get("g", 0.0), (now.g - last.g as Vector3).length())
		o["cam"] = maxf(o.get("cam", 0.0), (now.cam - last.cam as Vector3).length())
		o["step"] = maxf(o.get("step", 0.0), absf(now.d - last.d - car.speed * DT))
		if now.gear != last.gear:
			o["gears"] = int(o.get("gears", 0)) + 1
	last = now

## Puts the car on the way out, s metres from the mouth, rolling at v m/s, and lets it settle.
func _place(s: float, v: float, dir := 1.0) -> void:
	into = dir
	want_v = v
	var e := _exit() if _exit().available else main.world.exits()[0] as Dictionary
	var p := _at(e, s, side * dir)
	var q := _at(e, s + dir * 2.0, side * dir)
	main._put_car(Transform3D(Basis.looking_at((q - p).normalized()), p + Vector3.UP * 0.06))
	var b: Vector3 = -main.car.global_basis.z * v
	main.car.linear_velocity = b
	if main.car.get("_om") != null and v > 0.0: # wheels and gear to match
		for i: int in main.car.wheels.size():
			main.car._om[i] = v / main.car._rad[i]
		var g := 1
		while g < main.car.spec.gears.size() and v / main.car._rad[main.car.wheels.size() - 1] * main.car.spec.gears[g - 1] * main.car.spec.final_drive * 9.55 > main.car.redline * 0.8:
			g += 1
		main.car.gear = g

func _until(cond: Callable, limit: float) -> bool:
	var t := sim
	while not cond.call() and sim - t < limit:
		await process_frame
	return cond.call()

func _roam() -> void:
	main.start_drive("free")
	await _frames(3)
	_go_to_exit()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

## In a world with several exits, stand at the one this test is about.
func _go_to_exit() -> void:
	var e: Dictionary = main.world.exit_by_id(a.exit) if main.world_id == a.from else main.world.exit_by_id(_twin)
	if e.is_empty():
		e = main.world.exits()[0]
	main._put_car(Transform3D(Basis.IDENTITY, e.approach + Vector3.UP * 0.1))
var _twin := ""

# --- parts -----------------------------------------------------------------------------------------------

## One crossing, from `s` metres before the mouth at v m/s, until the car is `beyond` metres past the line.
func _cross(s: float, v: float, beyond := 60.0) -> Dictionary:
	_go_to_exit()
	var e := _exit()
	_twin = e.to_exit if main.world_id == a.from else a.exit
	var n0: int = x.count
	var from: String = main.world_id
	await _place(s - 20.0, minf(v, 11.0) if s > 0.0 else v)
	var limit := (absf(s) + 700.0) / v * 1.5 + 20.0
	jump.clear()
	last.clear()
	if s > 0.0: # start close by: wait for the next world, as if it had been loading since the exit road
		await _until(func() -> bool: return x.phase != 0, 5.0)
		want_v = 0.0
		await _until(func() -> bool: return x.phase == 4, 40.0)
		_place(s, v)
		await _frames(2)
	var t0 := sim
	await _until(func() -> bool: return sim - t0 > 0.7, 2.0)
	last.clear()
	jump.clear()
	watch = true
	var covered := false
	var t := sim
	var slowed := 0
	while x.count == n0 and sim - t < limit:
		covered = covered or x._cover > 0.0
		if x._job and x.phase < 4:
			slowed = x._job.slowed
		await process_frame
	var line_v: float = main.car.speed
	into = -1.0 if x.count > n0 else 1.0
	await _until(func() -> bool: return main.world.exit_distance(main.car.global_position) > beyond, 30.0)
	watch = false
	await _until(func() -> bool: return not x.busy(), 10.0)
	return {"ok": x.count == n0 + 1 and main.world_id == e.to and from != main.world_id, "cover": covered, "slowed": slowed, "v": line_v, "load": x.load_ms, "slice": x.worst_slice}

## All that makes the engine set up the picture anew. On Adreno phones that could leave the 3D view black.
func _screen() -> String:
	var env: Environment = main.world.env
	return "msaa %d, scale %.2f, glow %s, adjustments %s, %s" % [root.msaa_3d, root.scaling_3d_scale, env.glow_enabled, env.adjustment_enabled, root.size]

func _t_drive() -> void:
	for id in (a.who as String).split(","):
		if main.state != 1:
			main.to_menu()
		if main.vehicle.id != id:
			main.select_vehicle(id)
			await _frames(3)
			while main._swapping:
				await process_frame
		await _roam()
		main.visual.set_paint(3)
		var top := {"car": 200.0, "bike": 200.0, "buggy": 185.0, "bus": 118.0}.get(id, 100.0) as float
		for kmh: float in [40.0, top]:
			for way in 2:
				var name: String = main.world_id
				main.car.nitro_level = 0.6
				main.dirt.value = 0.55
				var tod: String = main.world.time_names()[main._time_i]
				var screen := _screen()
				var r := await _cross(440.0 if kmh < 60.0 else -(_exit().approach_distance - 545.0), kmh / 3.6)
				var s: Dictionary = jump.get("swap", {})
				var d: Dictionary = jump.get("drive", {})
				ok(r.ok and not r.cover and r.slowed == 0, "%s %s -> %s at %.0f km/h: no cover, not slowed (loaded in %d ms, longest slice %.1f ms)" % [id, name, main.world_id, r.v * 3.6, r.load, r.slice])
				var good: bool = s.get("step", 9.0) < 0.02 and s.lat < 0.03 and s.h < 0.01 and s.v < maxf(d.v * 1.5, 0.1) and s.g < maxf(d.g * 1.5, 0.05) and s.cam < maxf(d.cam * 1.5, 0.02) and s.rpm < maxf(d.rpm * 1.5, 30.0) and s.fov < 0.1 and s.yaw < 0.002 and s.lean < 0.002 and s.bump < maxf(d.bump * 1.5, 0.002) and not s.has("gears")
				ok(good, "   the tick of the change: step off by %.1f mm, sideways %.1f mm, height %.1f mm, speed %.3f m/s, force %.3f g (%.3f elsewhere), camera %.1f mm (%.1f), rpm %.0f (%.0f), wheel %.2f rad/s" % [s.get("step", 9.0) * 1000.0, s.lat * 1000.0, s.h * 1000.0, s.v, s.g, d.g, s.cam * 1000.0, d.cam * 1000.0, s.rpm, d.rpm, s.spin])
				ok(s.nitro < 0.01 and s.dirt < 0.01 and main.vehicle.id == id and main.visual.paint_index == 3 and main.world.time_names()[main._time_i] == tod and main.car.speed > kmh / 3.6 * 0.8,
					"   kept: %s, paint, nitro %.2f, dirt %.2f, %s, %.0f km/h" % [id, main.car.nitro_level, main.dirt.value, tod, main.car.speed * 3.6])
				var entry: Dictionary = main.Worlds.find(main.world_id)
				ok(main.hud._net.mesh == main._map.near and st.get_value("world") == main.world_id and main.screens._world.id == main.world_id and main.screens._place_grid.get_child_count() == main._places.size() and root.find_world_3d() == main.world.get_viewport().find_world_3d(),
					"   map, places and last world are those of " + str(entry.name))
				ok(_screen() == screen, "   the screen's buffers stay as they are: " + screen)
				ok(main.car.wheels.all(func(w: RefCounted) -> bool: return w.grounded) and main.world.in_tunnel(main.car.global_position), "   on the road in the tunnel")

func _t_ten() -> void:
	await _roam()
	var nodes := {}
	var mem := {}
	var orphans := {}
	for i in int(a.n):
		var r := await _cross(460.0, 200.0 / 3.6, 60.0)
		await _frames(20)
		var w: String = main.world_id
		(nodes.get_or_add(w, []) as Array).append(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		(mem.get_or_add(w, []) as Array).append(snappedf(OS.get_static_memory_usage() / 1048576.0, 0.1))
		(orphans.get_or_add(w, []) as Array).append(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)))
		if not r.ok or r.cover:
			ok(false, "crossing %d: %s" % [i + 1, r])
	for w: String in nodes:
		var m: Array = mem[w]
		var o: Array = orphans[w]
		var n: Array = nodes[w]
		print("  in %s: nodes %s, memory MB %s, orphans %s" % [w, n, m, o])
		# solid trees and rocks round the car come and go with where it stands
		ok(absi(n[-1] - n[1]) <= 12 and absf(m[-1] - m[1]) < 2.0 and o[-1] <= o[0], "in %s nothing piles up over %d visits (%+d nodes, %+.1f MB)" % [w, n.size(), n[-1] - n[1], m[-1] - m[1]])
	ok(x.count >= int(a.n), "%d crossings" % x.count)

## Everything of the next world is gone and the game is as before.
func _alone(what: String, w: String, base: Array) -> void:
	await _until(func() -> bool: return not x.busy(), 30.0)
	await _frames(10)
	var n := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var m := OS.get_static_memory_usage() / 1048576.0
	ok(main.world_id == w and x.phase == 0 and x._cover <= 0.0 and absi(n - base[0]) <= 12 and m - base[1] < 3.0, "%s: still in %s, next world gone (%+d nodes, %+.1f MB)" % [what, w, n - base[0], m - base[1]])

func _base() -> Array:
	return [int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), OS.get_static_memory_usage() / 1048576.0]

func _t_back() -> void:
	await _roam()
	var w: String = main.world_id
	await _cross(460.0, 200.0 / 3.6) # once there and back, so that everything has been loaded before
	await _cross(460.0, 200.0 / 3.6)
	_go_to_exit()
	await _frames(10)
	var base := _base()
	# before the tunnel, while it is still being built
	await _place(-60.0, 12.0)
	ok(await _until(func() -> bool: return x.phase == 1, 6.0), "loading starts on the exit road")
	await _place(-40.0, 14.0, -1.0)
	x._near = 575.0
	await _until(func() -> bool: return x.phase == 0, 25.0)
	await _alone("turned back before the tunnel", w, base)
	# in the tunnel, with the next world ready
	await _place(300.0, 12.0)
	await _until(func() -> bool: return x.phase == 4, 40.0)
	ok(x.phase == 4 and main.world_id == w, "ready %.0f m before the line" % main.world.exit_distance(main.car.global_position))
	await _place(500.0, 20.0, -1.0)
	x._near = 20.0
	await _until(func() -> bool: return x.phase == 0, 25.0)
	await _alone("turned back in the tunnel", w, base)
	# and in again
	var r := await _cross(440.0, 25.0)
	ok(r.ok and not r.cover, "in again: crosses")
	r = await _cross(440.0, 25.0)
	ok(r.ok and main.world_id == w, "and back")
	# rolls over the line and back again at once
	await _place(480.0, 8.0)
	await _until(func() -> bool: return x.phase == 4, 40.0)
	var n0: int = x.count
	await _place(515.0, 8.0)
	await _until(func() -> bool: return x.count == n0 + 1, 20.0)
	into = -1.0
	await _until(func() -> bool: return main.world.exit_distance(main.car.global_position) > 6.0, 5.0)
	ok(x.busy() and main.world_id != w, "just over the line the old world is still there")
	await _place(main.world.Link.SWAP - 5.0, 8.0, 1.0)
	await _until(func() -> bool: return x.count == n0 + 2, 6.0)
	into = -1.0
	ok(x.count == n0 + 2 and main.world_id == w and x._cover <= 0.0, "back over it at once, without loading")
	await _until(func() -> bool: return main.world.exit_distance(main.car.global_position) > 40.0, 10.0)
	await _alone("then on its way", w, base)
	# parked on the line
	await _place(480.0, 8.0)
	await _until(func() -> bool: return x.phase == 4, 40.0)
	n0 = x.count
	await _place(530.0, 0.0)
	var t := sim
	await _until(func() -> bool: return sim - t > 4.0, 9.0)
	ok(x.count <= n0 + 1, "parked on the line: %d changes in 4 s" % (x.count - n0))

func _t_late() -> void:
	await _roam()
	for kmh: float in [200.0, 60.0]:
		Crossing.delay_ms = 14000 if kmh > 100.0 else 20000
		_go_to_exit()
		var from: String = main.world_id
		_twin = _exit().to_exit if from == a.from else a.exit
		await _place(100.0 if kmh > 100.0 else 330.0, 11.0)
		await _until(func() -> bool: return x.phase == 1, 6.0)
		_place(120.0 if kmh > 100.0 else 350.0, kmh / 3.6)
		var n0: int = x.count
		var g := 0.0
		var near := 1e9
		var bare := 0
		var hits := [0]
		var hit := func(_s: float, _p: Vector3) -> void: hits[0] += 1
		main.car.impact.connect(hit)
		var t := sim
		var shut := 0.0
		while x.count == n0 and sim - t < 60.0:
			var d: float = main.world.exit_distance(main.car.global_position)
			near = minf(near, d - float(x._exit.end))
			if sim - t > 0.5:
				g = maxf(g, absf(main.car.accel_g.z))
			if d < float(x._exit.end) + 100.0 and x._cover < 0.9:
				bare += 1
			shut = maxf(shut, x._cover)
			await process_frame
		into = -1.0
		ok(x.count == n0 + 1 and main.world_id != from, "%.0f km/h, loading takes %d s: gets there after %.1f s" % [kmh, Crossing.delay_ms / 1000, sim - t])
		ok(near > 20.0 and hits[0] == 0 and g < 0.95, "   stopped %.0f m before the closed end, no hit, at most %.2f g" % [near, g])
		ok(shut > 0.9 and bare == 0, "   the card covered the change (%d frames uncovered near the end)" % bare)
		main.car.impact.disconnect(hit)
		want_v = 15.0
		await _until(func() -> bool: return x._cover <= 0.0, 5.0)
		ok(x._cover <= 0.0 and not x._layer.visible, "   and is gone again")
		main._put_car(main.world.spawn_transform())
		Crossing.delay_ms = 0
		await _until(func() -> bool: return not x.busy(), 20.0)

func _t_leave() -> void:
	await _roam()
	var w: String = main.world_id
	await _cross(460.0, 200.0 / 3.6)
	await _cross(460.0, 200.0 / 3.6)
	_go_to_exit()
	await _frames(10)
	var base := _base()
	Crossing.delay_ms = 1500
	# pause in the middle of loading
	await _place(200.0, 11.0)
	await _until(func() -> bool: return x.phase == 1, 6.0)
	main.pause()
	var p: Vector3 = main.car.global_position
	var t := Time.get_ticks_msec()
	while x.phase != 4 and Time.get_ticks_msec() - t < 30000:
		await process_frame
	ok(x.phase == 4 and main.car.global_position.is_equal_approx(p) and main.state == 4, "paused while loading: the world gets ready, the car stands still")
	main.resume()
	# reset in the tunnel
	main.reset_to_road()
	await _until(func() -> bool: return false, 0.3)
	ok(main.world_id == w and main.world.in_tunnel(main.car.global_position) and x.phase == 4, "reset in the tunnel stays there, the next world stays ready")
	# quick travel out of the tunnel
	main.pause()
	main.travel(0)
	await _until(func() -> bool: return x.phase == 0, 2.0)
	await _alone("travelled away from the tunnel", w, base)
	# the menu, while the thread works
	_go_to_exit()
	await _place(200.0, 11.0)
	await _until(func() -> bool: return x.phase == 1, 6.0)
	main.pause()
	main.to_menu()
	ok(main.state == 1 and x.phase == 0, "to the menu while loading")
	await _until(func() -> bool: return not x.busy(), 20.0)
	ok(not x.busy() and main.world_id == w, "nothing is left of the next world")
	# another world from the menu while the thread works
	await _roam()
	await _place(200.0, 11.0)
	await _until(func() -> bool: return x.phase == 1, 6.0)
	main.to_menu()
	main.switch_world("coast")
	await process_frame
	while main.state != 1:
		await process_frame
	ok(main.world_id == "coast" and not x.busy(), "the menu opens the coast in the middle of it")
	Crossing.delay_ms = 0
	main.switch_world(w)
	await process_frame
	while main.state != 1:
		await process_frame
	# right after a change
	await _roam()
	await _place(480.0, 14.0)
	await _until(func() -> bool: return x.phase == 4, 40.0)
	var n0: int = x.count
	var before: String = main.world_id # not always w: the car drives on while it waits and may have crossed already
	await _place(500.0, 20.0)
	await _until(func() -> bool: return x.count > n0, 10.0)
	into = -1.0
	main.reset_to_road()
	await _until(func() -> bool: return false, 0.4)
	var there: String = main.world_id
	ok(there != before and main.world.nearest_road(main.car.global_position).dist < 4.0 and main.car.global_basis.y.y > 0.9, "reset right after the change: on the road of %s (from %s, %.1f m from the middle, upright %.2f, %.0f km/h)" % [there, before, main.world.nearest_road(main.car.global_position).dist, main.car.global_basis.y.y, main.car.linear_velocity.length() * 3.6])
	main.pause()
	ok(main.screens._place_grid.get_child_count() == main._places.size(), "the map lists the places of " + there)
	main.travel(1)
	await _until(func() -> bool: return false, 0.6)
	ok(main.car.global_position.distance_to(main._places[1].transform.origin) < 3.0, "quick travel right after it: " + str(main._places[1].name))
	await _until(func() -> bool: return not x.busy(), 10.0)
	main.to_menu()
	ok(main.world_id == there and st.get_value("world") == there, "the menu shows " + there)
	# Time Trial
	main.start_drive("trial")
	await _until(func() -> bool: return main.state == 3, 9.0)
	main.world.focus_at(_at(main.world.exits()[0], 300.0, 2.0))
	main.car.reset_to(Transform3D(Basis.IDENTITY, _at(main.world.exits()[0], 300.0, 2.0) + Vector3.UP * 0.1))
	main.set_physics_process(true)
	await _until(func() -> bool: return x.busy(), 2.0)
	ok(not x.busy() and main.trial, "Time Trial never loads another world")
	main.to_menu()

func _t_missing() -> void:
	await _roam()
	var w: String = main.world_id
	var e := _exit()
	var real: String = e.to
	print("  (errors about a world that did not build are expected)")
	for bad: String in ["nowhere", "coast"]: # not in the list; there, but without the exit
		e.to = bad
		_go_to_exit()
		await _frames(5)
		await _place(300.0, 25.0)
		ok(await _until(func() -> bool: return x._closed == e.id, 20.0), "%s: noticed" % bad)
		var turned := await _until(func() -> bool: return x._cover >= 1.0, 40.0)
		await _until(func() -> bool: return not main.world.in_tunnel(main.car.global_position), 5.0)
		want_v = 0.0
		ok(turned and main.world_id == w and not main.world.in_tunnel(main.car.global_position), "%s: driven on, put back in front of the tunnel" % bad)
		await _until(func() -> bool: return x._cover <= 0.0, 3.0)
		ok(x._cover <= 0.0 and not x.busy() and (-main.car.global_basis.z as Vector3).dot((e.portal as Transform3D).basis.z) > 0.7, "%s: facing away, picture back" % bad)
		main._put_car(main.world.spawn_transform())
		await _frames(20)
	e.to = real
	var r := await _cross(440.0, 25.0)
	ok(r.ok, "with the world there again, it crosses")

## game/shader_list.json names every shader of the worlds that exits lead to. write=1 writes it anew.
func _t_shaders() -> void:
	var W: GDScript = load("res://game/shader_warmup.gd")
	var all := {}
	var ids := {}
	for e: Dictionary in main.Worlds.list():
		if e.data == "":
			continue
		var w: Node3D = main.Worlds.make(e)
		w.set_quality(0)
		w.build()
		var tiers := {}
		for tier in 3:
			w.set_quality(tier)
			tiers[str(tier)] = Array(W.shaders_of(w))
		if not w.exits().is_empty():
			ids[e.id] = tiers
		w.free()
	all = ids
	if a.has("write"):
		var f := FileAccess.open(W.LIST, FileAccess.WRITE)
		f.store_string(JSON.stringify(all, "\t") + "\n")
		f.close()
	for id: String in all:
		for tier: String in all[id]:
			var have: PackedStringArray = W.listed(id, int(tier))
			var missing: Array = (all[id][tier] as Array).filter(func(k: String) -> bool: return not have.has(k))
			ok(missing.is_empty(), "%s tier %s: %d shaders listed%s" % [id, tier, have.size(), "" if missing.is_empty() else ", missing %s: run with parts=shaders write=1" % [missing]])
