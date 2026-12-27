extends "res://tests/journey_test.gd"
## Pictures: HEAVY_MAX=120 tools/heavy.sh godot --resolution 1600x720 --fixed-fps 60 -s res://tests/journey_shots.gd -- out=/dir shots=splash [v=13] [vehicle=car] [side=right]

var cam := Camera3D.new()

func _run() -> void:
	for s in OS.get_cmdline_user_args():
		a[s.get_slice("=", 0)] = s.get_slice("=", 1)
	st = root.get_node("Settings")
	st.use_profile("journeyshots")
	st.set_values({"quality": int(a.get("q", 2)), "master_vol": 0.0, "camera": 0, "steer_side": a.get("side", "right"), "journeys": {}})
	for s in (a.shots as String).split(","):
		await call("_s_" + s)
	quit()

func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var f := "%s/%s%s_%dx%d.png" % [a.out, n, a.get("tag", ""), img.get_width(), img.get_height()]
	img.save_png(f)
	print(f.get_file(), "  draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))

func _s_splash() -> void:
	await _boot("forest", a.get("vehicle", "car"))
	await main.start_drive("free")
	for i in main._places.size():
		if main._places[i].name == "River Ford":
			main._put_car(main._places[i].transform)
	root.add_child(cam)
	var v := float(a.get("v", "13"))
	var wet := 0
	for i in 120 * 16:
		await _follow(v)
		if main.water.share > 0.0:
			wet += 1
		if wet in [14, 60]:
			await _save("splash_chase%d" % wet)
			main.touch.visible = false
			main.hud.visible = false
			var x: Transform3D = main.car.get_global_transform_interpolated()
			cam.global_position = x * Vector3(4.6, 1.5, -5.5)
			cam.look_at(x * Vector3(0, 0.5, 0))
			cam.fov = 48.0
			cam.make_current()
			await process_frame
			await _save("splash_side%d" % wet)
			main.camera.make_current()
			main.touch.visible = true
			main.hud.visible = true
			wet += 1
		if wet > 62 and main.water.share == 0.0:
			for k in 50:
				await _follow(v)
			await _save("splash_after")
			break
	main.car.freeze = true

func _s_map() -> void:
	await _boot("country", "bus")
	main.screens.open("travel")
	main.screens.travel_map().pick("snow")
	await _frames(5)
	await _save("travel_map")
	main.screens.open("worlds")
	await _frames(5)
	await _save("picker")
	await main.start_drive("free")
	await _frames(20)
	main.pause()
	await _frames(5)
	await _save("pause")

func _s_journey() -> void:
	await _boot("country", "bus")
	main.screens.open("journeys")
	await _frames(5)
	await _save("journeys")
	await main.start_journey("hill_line")
	await _until(func() -> bool: return main.state == 3, 60.0)
	for i in 120 * 9:
		await _follow_way(11.0)
	await _save("journey_drive")
	st.set_value("steer_side", "left")
	await _frames(3)
	await _save("journey_left")
	main.pause()
	main.screens.open("map")
	await _frames(3)
	await _save("journey_map")
	main.resume()
	_near_goal()
	await _stand(func() -> bool: return main.journey.hold > 0.6)
	await _save("journey_stop")
	main.touch.visible = false
	main.hud.visible = false
	root.add_child(cam)
	cam.far = 3000.0
	cam.global_position = main.car.global_transform * Vector3(5.0, 1.9, -7.5)
	cam.look_at(main.car.global_transform * Vector3(1.0, 1.4, -3.4))
	cam.make_current()
	await _frames(2)
	await _save("journey_door")
	main.camera.make_current()
	main.set_process(true)
	await _stand(func() -> bool: return main.journey.at == 1)
	main.journey.over = true
	main._over_t = 0.0
	await _stand(func() -> bool: return main.state == 5)
	await _frames(3)
	await _save("journey_results")

func _s_menu() -> void:
	await _boot("desert", "buggy")
	await _frames(5)
	await _save("menu")
	main.screens.open("travel")
	await _frames(5)
	await _save("travel_map")
	await main.start_journey("long_way")
	await _until(func() -> bool: return main.state == 3, 60.0)
	for i in 120 * 6:
		await _follow_way(14.0)
	await _save("journey_buggy")
