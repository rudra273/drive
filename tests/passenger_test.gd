extends SceneTree
## People at the stops of the bus journey. Exit code 1 on failure.
## HEAVY_MAX=120 tools/heavy.sh godot --headless --fixed-fps 60 -s res://tests/passenger_test.gd -- stops=0,1
## With a window, out=<dir> also takes pictures of each stop.

var a := {"stops": "0,1,2,3,4,5,6", "out": "", "time": "0"}
var fails := 0
var main: Node
var eye: Camera3D

func _initialize() -> void:
	_run.call_deferred()

func ok(cond: bool, what: String) -> void:
	print(("  ok    " if cond else "  FAIL  ") + what)
	if not cond:
		fails += 1

func _wait(s: float) -> void:
	for i in int(s * 60.0):
		await physics_frame

func _shot(n: String, from: Vector3, to: Vector3) -> void:
	if (a.out as String).is_empty():
		return
	if eye == null:
		eye = Camera3D.new()
		eye.fov = 50.0
		eye.far = 3000.0
		root.add_child(eye)
	eye.look_at_from_position(from, to)
	eye.make_current()
	main.hud.visible = false
	main.touch.visible = false
	for i in 3:
		await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("%s/%s.png" % [a.out, n])

func _run() -> void:
	for s in OS.get_cmdline_user_args():
		a[s.get_slice("=", 0)] = s.get_slice("=", 1)
	Engine.physics_ticks_per_second = 60
	var st := root.get_node("Settings")
	st.use_profile("passengertest")
	st.set_values({"quality": 1, "master_vol": 0.0, "prepare": "menu", "world_loading": "", "world": "country", "vehicle": "bus", "camera": 0})
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.add_child(main)
	current_scene = main
	while main.state != 1:
		await process_frame
	var Journeys: GDScript = load("res://game/journeys.gd")
	var def: Dictionary = Journeys.find("hill_line")
	for n: String in (a.stops as String).split(","):
		var i := int(n)
		var g: Dictionary = def.goals[i]
		if main.state != 1:
			main.to_menu()
		var done := []
		for k in i:
			done.append(def.goals[k].key)
		if main.world_id != g.world:
			await main.switch_world(g.world)
		var at: Transform3D = main.world.spawn_transform()
		for p: Dictionary in main._places:
			if p.name == g.place:
				at = p.transform
		var back: Dictionary = main.world.nearest_road(at.origin + at.basis.z * 90.0)
		st.set_journey("hill_line", {"done": done, "aboard": 14 if i else 0, "carried": 14, "points": 0, "comfort": 100.0, "time": 1.0, "metres": 1.0, "world": g.world, "pos": back.pos, "dir": at.origin - (back.pos as Vector3)})
		await main.start_journey("hill_line")
		while main.state != 3:
			await process_frame
		var j: RefCounted = main.journey
		var r: Node3D = main._riders
		await _wait(0.6)
		var on: int = j.exchange().y
		print("--- %d %s, %s: %d get off, %d on, %.0f m away" % [i, g.place, g.world, j.exchange().x, on, main.car.global_position.distance_to(j.spot_3d)])
		ok(r.people.size() == on, "%d people wait" % r.people.size())
		# Where the bus would come to stand.
		main._put_car(main.world.road_transform(j.spot_3d, r._along))
		main.car.brake = 1.0
		await _wait(0.4)
		var worst := 0.0
		var close := INF
		for p in r.people.filter(func(q: Object) -> bool: return not q.new):
			var y: float = main.world.terrain_height(p.home)
			worst = maxf(worst, absf(p.home.y - y))
			var road: Dictionary = main.world.nearest_road(p.home)
			close = minf(close, float(road.dist) - float(road.width) * 0.5)
		ok(on == 0 or (worst < 0.6 and close > 0.2), "they stand on the ground (%.2f m from the land) and %.1f m beside the road" % [worst, close])
		var c: Transform3D = main.car.global_transform
		await _shot("stop%d_a" % i, c * Vector3(7.5, 3.2, -14.0), c * Vector3(2.6, 0.9, -2.0))
		var before: int = j.at
		var opened := false
		for k in 60 * 9:
			main.car.brake = 1.0
			await physics_frame
			opened = opened or j._open
			if opened and k % 60 == 0 and k / 60 in [1, 3, 5]:
				c = main.car.global_transform
				await _shot("stop%d_%s" % [i, "bcd"[[1, 3, 5].find(k / 60)]], c * Vector3(7.5, 3.2, -14.0), c * Vector3(2.6, 0.9, -2.0))
			if j.at != before or j.over:
				break
		await _wait(0.2)
		ok(opened and (j.at != before or j.over), "stop served")
		var left: Array = r.people.filter(func(p: Object) -> bool: return not p.new)
		ok(left.is_empty(), "everybody who waited is in")
		if i > 0:
			ok(r.people.size() > 0 and r.people.all(func(p: Object) -> bool: return absf(p.pos.y - main.world.terrain_height(p.pos)) < 1.0), "%d got off, on the ground" % r.people.size())
	main.queue_free()
	await process_frame
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
