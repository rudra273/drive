extends "res://tests/race_test.gd"
## Pictures of a race and what the rivals cost to draw: HEAVY_MAX=120 tools/heavy.sh godot --resolution 1600x720 --fixed-fps 60 -s res://tests/race_shots.gd -- out=/dir [id=desert] [vehicle=buggy] [at=14,24] [side=right]
## Ends with a made-up finish, so the results show estimates for everybody else. Do not trust CPU figures of a debug build on another machine.


func _run() -> void:
	seed(5)
	st = root.get_node("Settings")
	st.use_profile("raceshots")
	st.set_values({"world": a.id, "vehicle": a.vehicle, "quality": 2, "race_best": {}, "race_level": 1, "mode": "race", "world_loading": "", "steer_side": a.get("side", "right"), "camera": 0})
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.add_child(main)
	current_scene = main
	await _until(func() -> bool: return main.state == 1, 120 * 60)
	await _until(func() -> bool: return false, 60)
	await _save("menu")
	main.screens._start.pressed.emit()
	await _until(func() -> bool: return main.state == 2, 120 * 20)
	await _until(func() -> bool: return false, 200)
	await _save("grid")
	await _until(func() -> bool: return main.state == 3, 120 * 8)
	var race: Node3D = main.race
	main.input.active = false
	for t: String in str(a.get("at", "14,24")).split(","):
		var c0 := Vector2(race.cost_ticks, race.cost_frames)
		var f0 := Engine.get_process_frames()
		while race.clock < float(t):
			_drive(race, 0.97)
			await physics_frame
		var c := (Vector2(race.cost_ticks, race.cost_frames) - c0) / (Engine.get_process_frames() - f0) / 1000.0
		await _save("race" + t)
		paused = true
		var all := await _count()
		for d: RefCounted in race.rivals:
			d.body.visible = false
		var fewer := await _count()
		for d: RefCounted in race.rivals:
			d.body.visible = true
		paused = false
		print("at %s s: whole picture %d draws %d triangles, rivals %d draws %d triangles; CPU %.3f ms ticks + %.3f ms drawing per frame" % [t, all.x, all.y, all.x - fewer.x, all.y - fewer.y, c.x, c.y])
	race.me.prog = race.goal - 5.0
	while main.state == 3:
		_drive(race, 0.8)
		await physics_frame
	await _until(func() -> bool: return false, 30)
	await _save("results")
	main.queue_free()
	await process_frame
	quit()


func _count() -> Vector2i:
	for i in 4:
		await process_frame
		RenderingServer.force_draw(false)
	return Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


func _save(n: String) -> void:
	await process_frame
	RenderingServer.force_draw(false) # also when the window is covered by another
	root.get_texture().get_image().save_png("%s/%s.png" % [a.get("out", "user://"), n])
