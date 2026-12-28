extends SceneTree
## A whole race, headless and faster than real time, the player on a simple autopilot:
## HEAVY_MAX=200 tools/heavy.sh godot --headless --fixed-fps 120 -s res://tests/race_test.gd -- [id=desert] [vehicle=buggy] [drive=0.82] [short=1]
## drive: share of the quickest speed the autopilot goes for, 0 = stays parked beside the grid. short=1: only the race, not contact and restart.

const Worlds := preload("res://game/worlds.gd")
var a := {"id": "desert", "vehicle": "buggy", "drive": "0.82", "short": "0", "level": "1"}
var main: Node
var st: Node
var fails := 0
var hits: Array[float] = []
var worst_at := "" ## where a rival was furthest off the ground
var _worst := 0.0
var _known := {}


func _initialize() -> void:
	for q in OS.get_cmdline_user_args():
		if "=" in q:
			a[q.get_slice("=", 0)] = q.get_slice("=", 1)
	_run.call_deferred()


func ok(cond: bool, what: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + what)
	fails += 0 if cond else 1


func _until(cond: Callable, ticks: int) -> void:
	while ticks > 0 and not cond.call():
		ticks -= 1
		await physics_frame


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	seed(7)
	st = root.get_node("Settings")
	st.use_profile("racetest")
	if Worlds.find(a.id).race == null: # a world that is not on the list yet can be tried like this, but not from the menu
		print("  %s has no race in game/worlds.gd" % a.id)
		quit(1)
		return
	st.set_values({"world": a.id, "vehicle": a.vehicle, "quality": 2, "race_best": {}, "race_level": int(a.level), "mode": "race", "world_loading": ""})
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.add_child(main)
	current_scene = main
	await _until(func() -> bool: return main.state == 1, 120 * 60)
	ok(main.world_id == a.id and main.screens._levels.visible, "menu offers the race in " + a.id)
	await process_frame
	var nodes := _nodes()
	for x in root.find_children("*", "", true, false):
		_known[x.get_instance_id()] = true
	main.screens._start.pressed.emit()
	await _until(func() -> bool: return main.state == 2, 120 * 20)
	var race: Node3D = main.race
	await _until(func() -> bool: return false, 30) # the map follows the car: let it draw the grid first
	var dots: Array = main.hud._open_dots if main._is_open else main.hud._dots
	var seen := 0
	for dot: Node2D in dots:
		seen += int(dot.is_visible_in_tree())
	ok(race != null and race.rivals.size() == 5 and seen == 5, "five rivals on the grid, %d on the map %s" % [seen, dots.map(func(d: Node2D) -> Vector2: return d.position.round())])
	if race == null:
		quit(1)
		return
	print("  %d lap(s) of %.0f m, line at s=%.0f, quickest lap %.0f s, setup so far %d ms" % [race.laps, race.line.length, race.start_s, race.line.lap_time(), Time.get_ticks_msec() - t0])
	await _until(func() -> bool: return main.state == 3, 120 * 8)
	ok(race.place == 6 and _apart() > 0.5 and _off_ground(race) < 0.06, "grid: last of six, %.1f m between cars, wheels within %.3f m of the ground" % [_apart(), _off_ground(race)])
	main.car.connect("impact", func(v: float, _p: Vector3) -> void: hits.append(v))
	await _race(race)
	if a.short == "0":
		await _again(nodes)
	print("%s: %d failed, %.0f s" % ["PASS" if fails == 0 else "FAIL", fails, (Time.get_ticks_msec() - t0) / 1000.0])
	main.queue_free()
	await process_frame
	quit(1 if fails > 0 else 0)


func _drive(race: Node3D, share: float) -> void:
	var car: RigidBody3D = main.car
	var line: RefCounted = race.line
	var s: float = race.me.s
	var i: int = int(s / line.step) % line.n
	var v: float = line.speed[(i + int(car.speed * 0.25 / line.step)) % line.n] * share
	var ahead: float = 6.0 + car.speed * 0.42
	var lat: float = line.off[int(fposmod(s + ahead, line.length) / line.step) % line.n]
	# round anybody slower in front
	for d: RefCounted in race.rivals:
		var gap: float = wrapf(d.s - s, -line.length * 0.5, line.length * 0.5)
		if gap > 0.0 and gap < 9.0 + car.speed * 0.6 and absf(d.lat - race.me.lat) < 2.6:
			lat = clampf(d.lat + (2.9 if d.lat < 0.0 else -2.9), 1.0 - line.half[i], line.half[i] - 1.0)
			if gap < 8.0 and absf(d.lat - race.me.lat) < 2.3:
				v = minf(v, d.v)
	var aim: Vector3 = car.global_transform.affine_inverse() * line.place(s + ahead, lat).origin
	car.steer = clampf(atan(2.0 * aim.x / maxf(aim.x * aim.x + aim.z * aim.z, 1.0) * 2.8) / 0.55, -1.0, 1.0)
	car.throttle = clampf((v - car.speed) * 0.5 + 0.1, 0.0, 1.0)
	car.brake = clampf((car.speed - v - 0.7) * 0.25, 0.0, 1.0)


func _race(race: Node3D) -> void:
	main.input.active = false
	var share := float(a.drive)
	var bad_place := 0
	var off := 0.0
	var out := -9.0
	var deep := 0.0
	var slow := 0
	var n := 0
	var swaps := 0
	var last := 0
	var t := 0
	var c0 := Vector2(race.cost_ticks, race.cost_frames)
	while t < 120 * 480 and not (race.rivals.all(func(d: RefCounted) -> bool: return d.finished) and (race.me.finished or share <= 0.0)):
		if race.me.finished:
			main._over_t = 5.0 # keeps going until the last one is home
		if share > 0.0:
			_drive(race, share)
		else:
			main.car.brake = 1.0
			race._soft = 1.0
		await physics_frame
		t += 1
		if t % 30 == 0:
			n += 1
			off = maxf(off, _off_ground(race))
			race._rank()
			var p := 1
			for d: RefCounted in race.rivals:
				out = maxf(out, absf(d.lat) - race.line.half[int(d.s / race.line.step) % race.line.n])
				slow += 1 if d.v < 3.0 and race.clock > 6.0 else 0
				p += 1 if (d.finished and (not race.me.finished or d.time < race.me.time)) or (not d.finished and not race.me.finished and d.prog > race.me.prog) else 0
			bad_place += 0 if p == race.place else 1
			deep = maxf(deep, -_apart())
			swaps += 1 if p != last else 0
			last = p
	var c := (Vector2(race.cost_ticks, race.cost_frames) - c0) / t / 1000.0
	for r: Dictionary in race.results():
		print("    %d %-7s %7.2f s  +%.1f%s" % [r.place, r.name, r.time, r.gap, "" if r.done else "  (estimate)"])
	ok(race.rivals.all(func(d: RefCounted) -> bool: return d.finished), "every rival finishes")
	if share > 0.0:
		ok(race.me.finished, "the player finishes: %d of 6 after %.1f s, %d changes of place, resets and knocks %s" % [race.place, race.me.time, swaps, hits.map(func(h: float) -> float: return snappedf(h, 0.1))])
	ok(off < 0.12, "rivals stay on the ground: worst wheel %.3f m off it in %d looks (%s)" % [off, n, worst_at])
	ok(out < 0.0, "and on the road: middle of a car %.2f m inside the edge at least" % -out)
	ok(bad_place == 0, "positions agree with the distances in all %d looks" % n)
	ok(deep < 0.8, "rivals keep clear of each other: deepest overlap %.2f m" % maxf(deep, 0.0))
	ok(slow == 0, "nobody gets stuck (%d looks below 11 km/h)" % slow)
	print("  CPU: %.3f ms per tick, %.3f ms per frame; at 60 fps %.3f ms" % [c.x, c.y, c.x * 2.0 + c.y])
	ok(c.x * 2.0 + c.y < 0.6, "within 0.6 ms")
	if share > 0.0:
		main._over_t = 0.1
		await _until(func() -> bool: return main.state == 5, 240)
		ok(main.state == 5 and main.screens.page == "results", "results shown")
		var best: Dictionary = st.race_best(a.id, a.vehicle, int(a.level))
		ok(int(best.get("place", 0)) == race.place and absf(float(best.time) - race.me.time) < 0.01, "best result saved: " + str(best))


## Contact, a shortcut, a reset, then out in the middle of it.
func _again(nodes: int) -> void:
	main.screens.restart_requested.emit()
	await _until(func() -> bool: return main.state == 3, 120 * 8)
	var race: Node3D = main.race
	main.input.active = false
	ok(race != null and race.clock < 0.1 and race.place == 6, "restart: a new race from the grid")
	await _until(func() -> bool: return race.clock > 7.0, 120 * 9)
	for how: String in ["behind", "side"]:
		var d: RefCounted = race.rivals[2]
		var x: Transform3D = race.line.place(d.s - (9.0 if how == "behind" else 0.0), d.lat + (0.0 if how == "behind" else 2.9 * (1.0 if d.lat < 0.0 else -1.0)))
		main._move_car(x.translated(x.basis.y * 0.05))
		main._s = main.world.track_position(main.car.global_position).s
		race.player_moved(main._s)
		race._soft = 0.0
		var side := x.basis.x * (0.0 if how == "behind" else -5.0 * (1.0 if d.lat < 0.0 else -1.0))
		main.car.linear_velocity = -x.basis.z * (d.v + (11.0 if how == "behind" else 0.0)) + side
		hits.clear()
		var up := 1.0
		var rise := 0.0
		var near := INF
		for i in 240:
			await physics_frame
			up = minf(up, main.car.global_basis.y.y)
			rise = maxf(rise, main.car.global_position.y - race.line.place(race.me.s, race.me.lat).origin.y)
			near = minf(near, (d.body.global_position - main.car.global_position).slide(Vector3.UP).length())
		ok(not hits.is_empty() and hits.max() < 7.0 and up > 0.9 and rise < 0.5, "hit from %s: %s m/s, tilt %.0f deg, %.2f m up, closest %.2f m" % [how, hits.map(func(h: float) -> float: return snappedf(h, 0.1)), rad_to_deg(acos(minf(up, 1.0))), rise, near])
	var before: float = race.me.prog
	main._move_car(main.world.respawn_transform(race.me.s + 400.0))
	await _until(func() -> bool: return false, 30)
	ok(absf(race.me.prog - before) < 40.0 and absf(wrapf(main._s - race.me.s, -100.0, 100.0)) < 5.0, "400 m left out: put back")
	main.pause()
	var c: float = race.clock
	for i in 30:
		await physics_frame
	ok(race.clock == c and main.state == 4, "pause stops the race")
	main.resume()
	main.pause()
	main.screens.menu_requested.emit()
	for i in 4:
		await process_frame
	# The table on the results page stays until the next one, as it does for a Time Trial.
	var now: int = _nodes() - main.screens._results_box.find_children("*", "", true, false).size()
	ok(main.state == 1 and main.race == null and not is_instance_valid(race) and now == nodes, "left in the middle: nothing stays behind (%d nodes, %d before)" % [now, nodes])
	if now != nodes:
		for x in root.find_children("*", "", true, false):
			if not _known.has(x.get_instance_id()) and not main.screens._results_box.is_ancestor_of(x) and not main.world.is_ancestor_of(x):
				print("    new: ", x.get_path())
	main.start_drive("free")
	ok(main.race == null and main.roam == main._is_open and not main.hud._open_dots[0].visible, "Free Roam afterwards is as before")
	main.to_menu()


## Without the world, which keeps solid props only around the car and so has now more of them, now fewer.
func _nodes() -> int:
	return int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - main.world.find_children("*", "", true, false).size()


## How far the lowest or highest wheel of any rival is from what a ray of its own finds.
func _off_ground(race: Node3D) -> float:
	var worst := 0.0
	var space: PhysicsDirectSpaceState3D = main.car.get_world_3d().direct_space_state
	for d: RefCounted in race.rivals:
		var x: Transform3D = d.body.global_transform
		var sum := 0.0
		for w: Vector2 in [Vector2(-0.94, -1.4), Vector2(0.94, -1.4), Vector2(-0.94, 1.4), Vector2(0.94, 1.4)]:
			var p := x * Vector3(w.x, 0.0, w.y)
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 30.0, 1, [main.car.get_rid()])
			var hit := space.intersect_ray(q)
			sum += p.y - (hit.position as Vector3).y if hit else 99.0
		# the body moves on its springs, so the mean of its four corners counts, less that movement
		var o: float = absf(sum * 0.25 - d._y)
		worst = maxf(worst, o)
		if o > _worst:
			_worst = o
			worst_at = "s=%.0f, %.1f m off the middle, %.0f km/h, %s" % [d.s, d.lat, d.v * 3.6, d.body.global_position.round()]
	return worst


## Smallest gap between two rivals, negative when they overlap.
func _apart() -> float:
	var least := INF
	var r: Array = main.race.rivals
	var l: float = main.race.line.length
	for i in r.size():
		for j in i:
			least = minf(least, maxf(absf(wrapf(r[i].s - r[j].s, -l * 0.5, l * 0.5)) - 4.9, absf(r[i].lat - r[j].lat) - 2.26))
	return least
