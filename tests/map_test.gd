extends SceneTree
## The big map and a point set on it, with real touches, in every mode. Exit code 1 on failure.
## HEAVY_MAX=200 tools/heavy.sh godot --headless --fixed-fps 120 -s res://tests/map_test.gd -- parts=free,race,trial,journey,coast
## With a window, out=<dir> also takes pictures.

var a := {"parts": "free,race,trial,journey,coast", "out": ""}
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
	st.use_profile("maptest")
	st.set_values({"quality": 1, "master_vol": 0.0, "prepare": "menu", "world_loading": "", "world": "forest", "vehicle": "car"})
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.add_child(main)
	current_scene = main
	await _until(func() -> bool: return main.state == 1, 60.0)
	for part in (a.parts as String).split(","):
		print("--- " + part)
		ended = false
		if main.state != 1:
			main.to_menu()
		await call("_t_" + part)
		ok(ended, "part %s ran to its end" % part)
	main.queue_free()
	await _frames(2)
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _until(cond: Callable, limit: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t0 > limit * 1000.0:
			return false
		await process_frame
	return true

func _shot(n: String) -> void:
	if (a.out as String).is_empty():
		return
	await _frames(3)
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png("%s/%s.png" % [a.out, n])

func _touch(p: Vector2, down: bool, id := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.pressed = down
	e.position = root.get_final_transform() * p
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await _frames(2)

func _slide(from: Vector2, to: Vector2, id := 0) -> void:
	for i in 6:
		var e := InputEventScreenDrag.new()
		e.index = id
		e.position = root.get_final_transform() * from.lerp(to, (i + 1) / 6.0)
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame

func _tap(p: Vector2) -> void:
	await _touch(p, true)
	await _touch(p, false)

func _goto(world: String, vehicle: String, mode: String) -> void:
	if main.world_id != world:
		await main.switch_world(world)
	if main.vehicle.id != vehicle:
		await main.select_vehicle(vehicle)
	await main.start_drive(mode)
	await _until(func() -> bool: return main.state == 3, 30.0)
	await _frames(20)

func _open() -> Control:
	await _tap((main.hud.map_rect() as Rect2).get_center())
	ok(main.state == 4 and main.screens.page == "map", "a tap on the small map opens the big one")
	return main.screens.world_map()

## Sets a point about `far` metres from the car along the main road.
func _point(far: float) -> void:
	var map := await _open()
	var s: float = main.world.track_position(main.car.global_position).s
	var t: Vector3 = main.world.respawn_transform(s + far).origin
	await _tap(map.global_position + map.at(Vector2(t.x, t.z)))
	ok(main.trip != null, "a tap on the map sets a point")
	ok(main.trip.spot.distance_to(Vector2(t.x, t.z)) < 60.0 and main.trip.distance > 30.0, "it is on the road there: %.0f m off, %.0f m to drive, %s" % [main.trip.spot.distance_to(Vector2(t.x, t.z)), main.trip.distance, main.trip.title])
	ok(main.screens._point_box.visible and map._goal == main.trip.spot and main._marker.visible, "map, text and light show it")

func _t_free() -> void:
	await _goto("forest", "car", "free")
	await _shot("free_hud")
	await _point(900.0)
	await _shot("free_map")
	var map: Control = main.screens.world_map()
	# Two fingers make it bigger, one moves it, neither sets a point.
	var was: Vector2 = main.trip.spot
	var c := map.global_position + map.size * 0.5
	var k: float = map._k
	await _touch(c - Vector2(60, 0), true, 0)
	await _touch(c + Vector2(60, 0), true, 1)
	await _slide(c + Vector2(60, 0), c + Vector2(240, 0), 1)
	await _touch(c + Vector2(240, 0), false, 1)
	await _touch(c - Vector2(60, 0), false, 0)
	ok(map._k > k * 1.8 and main.trip.spot == was, "two fingers: %.1f times as big" % (map._k / k))
	var mid: Vector2 = map._middle
	await _touch(c, true)
	await _slide(c, c + Vector2(120, 60))
	await _touch(c + Vector2(120, 60), false)
	ok(map._middle.distance_to(mid) > 20.0 and main.trip.spot == was, "one finger moves it")
	await _shot("free_zoom")
	main.go_back()
	ok(main.state == 3 and main.hud.journey == main.trip, "back goes on driving, with the arrow")
	await _frames(30)
	await _shot("free_trip")
	ok(main.trip.aim_on and main.hud._goal.visible, "arrow on")
	main._put_car(main.world.road_transform(main.trip.spot_3d, Vector3.FORWARD))
	await _frames(40)
	ok(main.trip == null and main.hud.journey == null and not main._marker.visible and not main.hud._goal.visible, "there: the point goes away")
	await _point(700.0)
	main.screens.point_cleared.emit()
	ok(main.trip == null and not main.screens._point_box.visible, "removed by hand")
	main.go_back()
	ended = true

func _t_race() -> void:
	await _goto("forest", "buggy", "race")
	ok(main.race != null, "race on")
	await _point(700.0)
	await _shot("race_map")
	main.go_back()
	await _frames(60)
	ok(main.state == 3 and main.race != null and main.trip != null, "the race goes on")
	await _shot("race_trip")
	ended = true

func _t_trial() -> void:
	await _goto("forest", "car", "trial")
	await _point(700.0)
	main.go_back()
	await _frames(30)
	var r: Dictionary = main.hud.rects()
	ok(not (r.goal as Rect2).intersects(r.map) and not (r.goal as Rect2).intersects(r.delta) and not (r.goal as Rect2).intersects(r.panel), "the plate covers nothing")
	await _shot("trial_trip")
	main.to_menu()
	ok(main.trip == null, "gone in the menu")
	ended = true

func _t_journey() -> void:
	await main.start_journey("hill_line", true)
	await _until(func() -> bool: return main.state == 3, 40.0)
	await _frames(30)
	ok(main.journey != null and main.hud.journey == main.journey, "journey on")
	await _point(500.0)
	main.go_back()
	await _frames(30)
	ok(main.hud.journey == main.trip and main.hud._aboard.visible, "own point first, passengers still shown")
	await _shot("journey_trip")
	main.clear_point()
	await _frames(5)
	ok(main.hud.journey == main.journey and main._marker.visible, "then the journey's goal again")
	ended = true

func _t_coast() -> void:
	await _goto("coast", "car", "free")
	await _point(900.0)
	await _shot("coast_map")
	main.go_back()
	await _frames(40)
	ok(main.trip.aim_on and main.hud._goal.visible, "arrow on")
	await _shot("coast_trip")
	main._move_car(main.world.respawn_transform(main.world.track_position(main.trip.spot_3d).s))
	await _frames(40)
	ok(main.trip == null, "there")
	ended = true
