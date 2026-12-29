extends SceneTree
## Water, travel map and journeys in the real game. Exit code 1 on failure.
## HEAVY_MAX=120 tools/heavy.sh godot --headless --fixed-fps 60 -s res://tests/journey_test.gd -- parts=water
## parts: water, map, journeys. map also checks game/world_links.json against the worlds; parts=links write=1 renews that file.

var a := {"parts": "water,map,journeys"}
var fails := 0
var ended := false
var main: Node
var st: Node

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
	if FileAccess.file_exists("user://settings_journeytest.cfg"):
		DirAccess.remove_absolute("user://settings_journeytest.cfg")
	st.use_profile("journeytest")
	st.set_values({"quality": 1, "master_vol": 0.0})
	for part in (a.parts as String).split(","):
		print("--- " + part)
		ended = false
		await call("_t_" + part)
		ok(ended, "part %s ran to its end" % part) # a script error leaves it early
	if main:
		main.queue_free()
		await _frames(2)
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)

func _boot(world: String, vehicle: String = "car") -> void:
	if main:
		main.queue_free()
		await _frames(3)
		paused = false
	st.set_values({"world": world, "vehicle": vehicle, "world_loading": ""})
	await _start()

func _start() -> void:
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.add_child(main)
	current_scene = main
	await _until(func() -> bool: return main.state == 1, 60.0)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _ticks(n: int) -> void:
	for i in n:
		await physics_frame

## limit: real seconds.
func _until(cond: Callable, limit: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t0 > limit * 1000.0:
			return false
		await process_frame
	return true

## One tick along the road at `v` m/s.
func _follow(v: float) -> void:
	var car: RigidBody3D = main.car
	main.input.active = false
	var fwd := -car.global_basis.z
	var r: Dictionary = main.world.nearest_road(car.global_position + fwd * (5.0 + car.speed * 0.45))
	var l := car.global_transform.affine_inverse() * (r.pos as Vector3)
	car.steer = clampf(atan2(l.x, -l.z) * 2.0, -1.0, 1.0)
	car.throttle = clampf((v - car.speed) * 0.5 + 0.1, 0.0, 1.0)
	car.brake = clampf((car.speed - v - 1.0) * 0.2, 0.0, 0.6)
	car.handbrake = 0.0
	await physics_frame

func _t_water() -> void:
	await _boot("coast")
	main.start_drive("free")
	await _until(func() -> bool: return main.state == 3, 20.0)
	await _ticks(30)
	ok(not main.world.has_method("water_height") and main.water.share == 0.0 and not main.water.too_deep, "a world that says nothing about water: dry")
	await _boot("forest")
	ok(main.world_id == "forest", "forest opens")
	main.start_drive("free")
	var at := -1
	for i in main._places.size():
		if main._places[i].name == "River Ford":
			at = i
	ok(at >= 0, "River Ford is on the map")
	main._put_car(main._places[at].transform)
	main.dirt.value = 0.8
	var deepest := 0.0
	var spray := 0
	var foam := false
	var sound := 0.0
	var dust := 0
	var wet_after := 0.0
	var before := 0.0
	var ticks := 0
	for i in 120 * 16:
		await _follow(11.0)
		if main.water.share > 0.0:
			ticks += 1
			for d: float in main.water.depth:
				deepest = maxf(deepest, d)
			var n := 0
			for k in main.effects._splash._n:
				n += 1 if main.effects._splash._age[k] < main.effects._splash._life[k] else 0
			spray = maxi(spray, n)
			foam = foam or main.effects._splash._falive
			sound = maxf(sound, db_to_linear(main.audio._loops["splash"].volume_db))
		elif ticks > 0:
			if before == 0.0:
				before = 1.0
				dust = i
			wet_after = maxf(wet_after, main.water.wet[main.water.wet.size() - 1])
			if i > dust + 60:
				break
	print("  ford: %d ticks in water, deepest %.2f m, %d clumps of spray, dirt %.2f, sound %.2f" % [ticks, deepest, spray, main.dirt.value, sound])
	ok(ticks > 40 and deepest > 0.08 and deepest < 0.40, "the ford is shallow water under the wheels (%.0f cm)" % (deepest * 100.0))
	ok(before > 0.0 and main.car.global_basis.y.y > 0.8, "driven through and out again")
	ok(spray > 8 and foam and main.water.plunges >= 1, "spray, foam and a splash on the way in")
	ok(sound > 0.02, "heard")
	ok(main.dirt.value < 0.6, "washes the car")
	ok(wet_after > 0.5, "wet tyres after it")
	# drag: the same speed, wet and dry
	var W: GDScript = load("res://game/water.gd")
	ok(W.DRAG.z < 8.0 and main.water.washed(main.car, 1.0) == 0.0, "nothing is washed off when dry")
	# deep water: the middle of the lake
	var lake := Vector3.INF
	for x in range(-1400, 1400, 40):
		for z in range(-1400, 1400, 40):
			var p := Vector3(x, 0, z)
			p.y = main.world.terrain_height(p)
			if main.world.water_depth(p) > 1.6:
				lake = p
	ok(lake != Vector3.INF, "there is deep water")
	if lake != Vector3.INF:
		main._put_car(Transform3D(Basis.IDENTITY, lake + Vector3.UP * 0.2))
		await _ticks(240)
		ok(main.water.depth.size() == 4 and main.world.water_depth(main.car.global_position) < 0.4 and main.world.nearest_road(main.car.global_position).dist < 8.0, "deep water puts the car back on the road")
	main.to_menu()
	ok(not main.effects._splash._alive and main.water.share == 0.0, "the menu is dry")
	ended = true

## The copy of the worlds' places and roads. write=1 renews it.
func _t_links() -> void:
	var Atlas: GDScript = load("res://game/atlas.gd")
	var Worlds: GDScript = load("res://game/worlds.gd")
	var now := {}
	for e: Dictionary in Worlds.list():
		var d: Dictionary = Atlas.scan(e)
		if not d.is_empty():
			now[e.id] = d
	var text := JSON.stringify(now, "\t", true) + "\n"
	if a.get("write", "0") == "1":
		var f := FileAccess.open(Atlas.FILE, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		print("  written: ", ", ".join(now.keys()))
	var was: Variant = JSON.parse_string(FileAccess.get_file_as_string(Atlas.FILE))
	for id: String in now:
		ok(was is Dictionary and JSON.stringify((was as Dictionary).get(id), "", true) == JSON.stringify(now[id], "", true), "world_links.json is up to date for " + id)
	ended = true

func _t_map() -> void:
	_t_links()
	var T: GDScript = load("res://ui/travel_map.gd")
	var Atlas: GDScript = load("res://game/atlas.gd")
	# layout order for worlds that do not exist
	var line: Array[Dictionary] = [{"a": "d", "b": "a", "open": true}, {"a": "a", "b": "c", "open": true}, {"a": "a", "b": "x", "open": true}, {"a": "c", "b": "gone", "open": false}]
	var o: Array = T.order(["lone", "a", "c", "d", "x"], line)
	ok(o.size() == 5 and o[4] == "lone" and absi(o.find("a") - o.find("d")) <= 2 and absi(o.find("a") - o.find("c")) <= 2, "joined worlds stand together, lone ones last: %s" % [o])
	await _boot("coast")
	main.screens._world_btn.pressed.emit()
	main.screens.open("travel")
	var map: Control = main.screens.travel_map()
	var ids: Array = main.screens._worlds.map(func(w: Dictionary) -> String: return w.id)
	ok(map._tiles.size() == ids.size(), "a tile for each of the %d worlds" % ids.size())
	var before := root.size
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 720), Vector2i(2400, 1080), Vector2i(960, 540)]:
		root.size = size
		await _frames(3)
		var rs: Dictionary = map.rects()
		var bad := ""
		var least := Vector2.INF
		for k: String in rs:
			var r: Rect2 = rs[k]
			if not root.get_visible_rect().encloses(r):
				bad += " %s off screen" % k
			least = least.min(r.size)
			for j: String in rs:
				if j > k and r.intersects(rs[j]):
					bad += " %s on %s" % [k, j]
		if map._start.get_global_rect().end.y > root.get_visible_rect().end.y or map._panel.get_combined_minimum_size().y > map.size.y + 1.0:
			bad += " panel too full"
		ok(bad.is_empty() and least.x >= 130.0 and least.y >= 120.0, "%s: tiles apart, on screen and big enough (%d x %d)%s" % [size, least.x, least.y, bad])
	root.size = before
	map.pick("coast")
	ok("own" in map._links.text, "a world without exits says so")
	var linked: Array = ids.filter(func(id: String) -> bool: return Atlas.way("desert", id).size() == 3)
	ok(not linked.is_empty() and Atlas.exit_towards("desert", linked[0]) != "" and Atlas.way("desert", "coast").is_empty() and Atlas.way("desert", "nowhere").is_empty(), "the way through the worlds: %s" % [Atlas.way("desert", linked[0])])
	main.go_back()
	ok(main.screens.page == "worlds", "back goes to where it was opened")
	main.screens.open("travel")
	map.pick("desert")
	map._start.pressed.emit()
	await _until(func() -> bool: return main.state == 3, 60.0)
	ok(main.state == 3 and main.world_id == "desert" and main.roam, "Start here drives off in that world")
	main.pause()
	main.screens.open("travel")
	ok(map._here == "desert" and map._start.text == "Keep driving", "from pause it knows where the car is")
	map._start.pressed.emit()
	ok(main.state == 3 and main.world_id == "desert", "and the drive goes on")
	ended = true

func _t_journeys() -> void:
	var J: GDScript = load("res://game/journeys.gd")
	var ids: Array = J.list().map(func(j: Dictionary) -> String: return j.id)
	print("  offered: ", ids)
	ok(ids == ["hill_line", "viewpoints", "long_way", "race_day"], "the four journeys can be driven in this build")
	var part: Dictionary = {"id": "t1", "name": "T1", "vehicles": ["bus"], "kind": "bus", "start": ["country", "Village Square"], "goals": [["country", "Village Square"], ["nowhere", "X"], ["country", "Beacon Hill"]]}
	var short := part.duplicate(true)
	short.merge({"id": "t2", "skip_missing": true}, true)
	var lost := part.duplicate(true)
	lost.merge({"id": "t3", "goals": [["country", "Village Square"], ["country", "No Such Place"]]}, true)
	var apart := part.duplicate(true)
	apart.merge({"id": "t4", "start": ["country", "Village Square"], "goals": [["country", "Beacon Hill"], ["coast", "Anywhere"]]}, true)
	J.extra.assign([part, short, lost, apart])
	ok(J.find("t1").is_empty() and J.find("t3").is_empty() and J.find("t4").is_empty(), "a missing world, place or road hides a journey")
	ok(J.find("t2").get("goals", []).size() == 2, "or shortens it where that is allowed")
	J.extra.clear()
	await _boot("desert", "car")
	main.screens.open("journeys")
	var list: Control = main.screens.journey_list()
	await _frames(2)
	ok(list._row.get_child_count() == 4 and root.get_visible_rect().encloses(list.get_global_rect()) and list._row.get_combined_minimum_size().y <= list.size.y + 1.0, "the page shows them and fits")
	# the bus route: other vehicle and other world than the present ones
	(list._row.get_node("hill_line").find_child("Go", true, false) as Button).pressed.emit()
	ok(await _until(func() -> bool: return main.state == 3, 90.0), "sets off")
	var j: RefCounted = main.journey
	ok(j != null and main.vehicle.id == "bus" and main.world_id == "country" and main.roam, "by bus, in the country")
	await _ticks(60)
	ok(j.title == "Village Square" and j.distance > 100.0 and j.aim_on and j.way != null and main.hud._goal.visible and main._marker.visible, "next goal, %.0f m by road, arrow, way and marker" % j.distance)
	_goal_layouts()
	# along the way for a while: it must get shorter
	var far: float = j.distance
	for i in 120 * 14:
		await _follow_way(9.0)
	ok(far - j.distance > 50.0, "the way leads there: %.0f m, then %.0f m" % [far, j.distance])
	# a stop: rolling through is not enough
	_near_goal()
	ok(j.at == 0, "a goal counts only when standing")
	ok(await _stand(func() -> bool: return j._open), "the door opens")
	ok(main.visual._doorway.visible or main.visual._door_want == 1.0, "and is seen")
	ok(await _stand(func() -> bool: return j.at == 1) and j.aboard > 0 and not j._open and j.title == "Stone Bridge", "%d people on board, on to %s" % [j.aboard, j.title])
	var c0: float = j.comfort
	j._swallow = 0.0
	for i in 60:
		main.car.accel_g = Vector3(0, 0, 0.7)
		j._feel(main.car, 1.0 / 120.0)
	ok(j.comfort < c0 - 3.0, "hard braking costs comfort: %d%%" % roundi(j.comfort))
	# reset and quick travel
	main.reset_to_road()
	await _ticks(5)
	ok(main.journey == j and j.at == 1, "survives a reset")
	main.pause()
	main.screens.open("map")
	ok(not main.screens._place_grid.visible and main.screens._map._goal != Vector2.INF, "the map shows the goal and offers no quick travel")
	main.travel(0)
	ok(main.state == 4, "nor does a tap on it")
	main.screens.open("travel")
	main.resume()
	# menu, then a restart of the app
	await _ticks(30)
	var at: Vector3 = main.car.global_position
	var people: int = j.aboard
	main.to_menu()
	ok(main.journey == null and not main.hud._goal.visible and not main._marker.visible, "the menu ends it")
	st.use_profile("journeytest") # reads the file again
	await _boot("desert", "car")
	main.start_journey("hill_line")
	ok(await _until(func() -> bool: return main.state == 3, 90.0), "goes on after a restart of the app")
	j = main.journey
	await _ticks(20)
	ok(j.at == 1 and j.aboard == people and main.world_id == "country" and main.vehicle.id == "bus" and main.car.global_position.distance_to(at) < 25.0, "same stop, same people, same place (%.0f m)" % main.car.global_position.distance_to(at))
	# on to the next world, through the tunnel
	for k in 2:
		_near_goal()
		await _stand(func() -> bool: return j.at == 2 + k)
	ok(j.at == 3 and not j.here and "Tunnel" in j.title and j.spot_on, "the next goal is in another world: %s, %s" % [j.title, j.line])
	await _ticks(30)
	var exit: Dictionary = j._exit
	ok(exit.get("to", "") == "hills" and j.way != null, "and the way leads to the right tunnel, %.0f m" % j.distance)
	main._put_car(exit.leave)
	var crossed := await _until_ticks(func() -> bool: return main.world_id == "hills", 120 * 150, 13.0)
	ok(crossed, "through the tunnel")
	await _ticks(120)
	ok(main.journey == j and j.here and j.title == "Tea Factory" and j.at == 3 and main.roam and j.spot_on, "the journey goes on in the hills: %s" % j.title)
	main.pause()
	var saved: Dictionary = st.journey("hill_line")
	var hills: Node3D = main.world
	ok(saved.get("world") == "hills" and not hills.in_tunnel(saved.pos), "saved outside the tunnel")
	main.resume()
	# the last stop and the results
	j.at = j.goals().size() - 2
	j._target()
	_near_goal()
	await _stand(func() -> bool: return j.at == j.goals().size() - 1)
	j.def.goals[-1] = {"world": "hills", "place": "Bus Stand", "key": "hills/last"}
	j._target()
	_near_goal()
	await _stand(func() -> bool: return main.state == 5)
	ok(main.state == 5 and main.screens.page == "results" and j.aboard == 0, "results: %s" % [j.results()])
	ok(st.journey("hill_line").is_empty() and st.values["journey_best"].has("hill_line"), "done is done: kept as a result, not as under way")
	main.to_menu()
	ok(main.journey == null and st.journey("hill_line").is_empty(), "and stays so in the menu")
	ended = true

## Puts the vehicle at the goal, on the road.
func _near_goal() -> void:
	main._put_car(main.world.road_transform(main.journey.spot_3d, -main.car.global_basis.z))

func _stand(cond: Callable) -> bool:
	main.input.active = false
	for i in 120 * 12:
		main.car.throttle = 0.0
		main.car.brake = 0.0
		main.car.handbrake = 1.0
		await physics_frame
		if cond.call():
			return true
	return false

func _until_ticks(cond: Callable, n: int, v: float) -> bool:
	for i in n:
		await _follow(v)
		if cond.call():
			return true
	return false

## One tick towards the arrow of the journey.
func _follow_way(v: float) -> void:
	var car: RigidBody3D = main.car
	main.input.active = false
	var r: Vector2 = main.journey._route.ahead(Vector2(car.global_position.x, car.global_position.z), 9.0 + car.speed * 0.6)
	var l := car.global_transform.affine_inverse() * Vector3(r.x, car.global_position.y, r.y)
	car.steer = clampf(atan2(l.x, -l.z) * 2.0, -1.0, 1.0)
	car.throttle = clampf((v - car.speed) * 0.5 + 0.1, 0.0, 1.0)
	car.brake = clampf((car.speed - v - 1.0) * 0.2, 0.0, 0.6)
	car.handbrake = 0.0
	await physics_frame

## The goal plate stays clear of every touch control and of the rest of the HUD.
func _goal_layouts() -> void:
	var before := root.size
	var bad := ""
	for size: Vector2i in [Vector2i(1600, 720), Vector2i(1280, 720), Vector2i(2400, 1080), Vector2i(960, 540)]:
		root.size = size
		for mode: String in ["wheel", "buttons", "tilt"]:
			for side: String in ["left", "right"]:
				st.set_values({"control": mode, "steer_side": side})
				main.touch.layout()
				main.hud.layout()
				var hs: Dictionary = main.hud.rects("15 off, 15 on   +440 comfort")
				var rs: Dictionary = main.touch.rects()
				if not hs.has("goal") or not hs.has("aboard"):
					bad += " nothing shown"
				for h: String in hs:
					if not root.get_visible_rect().encloses(hs[h]):
						bad += " %s off screen(%s)" % [h, size]
					for k: String in rs:
						if (hs[h] as Rect2).intersects(rs[k]):
							bad += " %s on %s(%s %s %s)" % [h, k, mode, side, size]
					for g: String in hs:
						if g > h and (hs[h] as Rect2).intersects(hs[g]):
							bad += " %s on %s(%s)" % [h, g, size]
	root.size = before
	st.set_values({"control": "wheel", "steer_side": "right"})
	main.touch.layout()
	main.hud.layout()
	ok(bad.is_empty(), "HUD clear of the touch controls on either side%s" % bad)
