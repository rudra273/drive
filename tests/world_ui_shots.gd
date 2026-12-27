extends SceneTree
## Pictures of the world screens: godot --resolution 1600x900 -s tests/world_ui_shots.gd -- out=/dir tag=16x9 world=stub shots=menu,picker,...
## world=stub uses tests/stub_open_world.gd. shots=preview saves a plain picture of the coast for ui/previews.

const Worlds := preload("res://game/worlds.gd")
var main: Node
var opts := {"out": "user://", "tag": "", "world": "stub", "shots": "menu,picker,roam,pause,map,trial,trialmap,notice"}

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if "=" in a:
			opts[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_run.call_deferred()

func _run() -> void:
	var st := root.get_node("Settings")
	st.use_profile("worldshots")
	st.set_value("world", "coast")
	st.set_value("quality", 2)
	st.set_value("mode", "free")
	st.set_value("show_fps", false)
	if opts.world == "stub":
		Worlds.extra = [{"id": "stub", "name": "Stub Grid", "blurb": "Flat test ground with a street grid", "scene": "res://tests/stub_open_world.gd"}]
		for e: Array in [["desert_", "Desert Canyon", "Red rock walls, long straights, dirt tracks and a dry lake bed."], ["snow_", "Snow Mountains", "Switchbacks, a frozen lake and quiet village roads."],
			["island_", "Tropical Island", "Palms, beaches and the road up the volcano."], ["country_", "Green Countryside", "Rolling fields, stone walls and farm lanes."]]:
			if Worlds.list().size() < 6:
				Worlds.extra.append({"id": e[0], "name": e[1], "blurb": e[2], "scene": "res://tests/stub_open_world.gd"})
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.add_child(main)
	current_scene = main
	while main.state != 1:
		await process_frame
	await _wait(0.8)
	var shots: PackedStringArray = opts.shots.split(",")
	if "preview" in shots:
		await main.start_drive("free")
		main.car.reset_to(main.world.respawn_transform(float(opts.get("s", "900"))))
		main.camera.snap()
		await _wait(2.5)
		main.hud.hide()
		main.touch.hide()
		main.screens.hide()
		await _wait(0.2)
		await _save("preview")
		quit()
		return
	if "coast" in shots:
		await _save("menu_coast")
	main.screens.world_picked.emit(opts.world)
	await _wait(0.1)
	while main.state != 1:
		await process_frame
	await _wait(0.8)
	for s in shots:
		match s:
			"menu": await _save(s)
			"notice":
				main.to_menu()
				main.screens.notice("Snow Mountains could not be opened, so you are back on the coast.")
				await _save(s)
			"picker":
				main.screens.open("worlds")
				await _save(s)
				main.go_back()
			"roam", "pause", "map":
				await _drive("free")
				if s != "roam":
					main.pause()
					if s == "map":
						main.screens.open("map")
				await _save(s)
				main.to_menu()
			"trial", "trialmap", "trialpause":
				await _drive("trial")
				if s != "trial":
					main.pause()
					if s == "trialmap":
						main.screens.open("map")
				await _save(s)
				main.to_menu()
	quit()

func _drive(mode: String) -> void:
	await main.start_drive(mode)
	while main.state != 3:
		await process_frame
	Input.action_press("dr_throttle")
	await _wait(3.0)
	Input.action_press("dr_right", 0.5)
	await _wait(0.5)
	Input.action_release("dr_right")
	await _wait(0.4)
	Input.action_release("dr_throttle")

func _wait(t: float) -> void:
	await create_timer(t, true).timeout

func _save(n: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(opts.out)
	root.get_texture().get_image().save_png("%s/%s_%s.png" % [opts.out, n, opts.tag])
