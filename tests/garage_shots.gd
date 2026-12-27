extends SceneTree
## Pictures of the garage and of every camera for every vehicle, taken in the real game, with draw calls and triangles.
## tools/heavy.sh godot --resolution 1600x720 -s tests/garage_shots.gd -- out=<dir> world=coast q=1 time=0 shots=menu,garage,views,bend,ghost,fall,dirt,nitro [who=bus,bike] [tag=x]
var a := {"out": "user://", "world": "coast", "q": "1", "time": "0", "place": "0", "shots": "garage", "who": "car,bus,bike", "tag": "", "secs": "5.0", "paint": "", "motion": "1"}
var main: Node
var st: Node

func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		a[s.get_slice("=", 0)] = s.get_slice("=", 1)
	_run.call_deferred()

func _run() -> void:
	st = root.get_node("Settings")
	st.use_profile("garageshots")
	var who := (a.who as String).split(",")
	for k: Array in [["quality", int(a.q)], ["world", a.world], ["world_loading", ""], ["vehicle", who[0]], ["control", "wheel"], ["auto_gears", true], ["master_vol", 0.0], ["camera", 0], ["camera_shake", a.motion == "1"], ["keep_clean", false], ["mode", "free"]]:
		st.set_value(k[0], k[1])
	st.set_time_of(a.world, int(a.time))
	main = (load("res://game/main.tscn") as PackedScene).instantiate()
	main.force_touch = true
	root.add_child(main)
	current_scene = main
	while main.state != 1:
		await process_frame
	main.quality.active = false
	main.quality.set_process(false)
	root.scaling_3d_scale = [0.6, 0.8, 1.0][int(a.q)]
	for id in who:
		main.select_vehicle(id)
		await process_frame
		while main._swapping:
			await process_frame
		if a.paint != "":
			main.screens.garage()._swatches.get_child(int(a.paint)).pressed.emit()
		await _wait(0.5)
		print("%s: video memory %.1f MB, static %.1f MB" % [id, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, OS.get_static_memory_usage() / 1048576.0])
		for s: String in (a.shots as String).split(","):
			await call("_" + s, id)
		main.to_menu()
	quit()

func _menu(id: String) -> void:
	main.screens.open("menu")
	await _wait(0.4)
	await _save("menu_" + id)

func _garage(id: String) -> void:
	main.screens.open("garage")
	for i in 3:
		await _wait(0.5 if i == 0 else 5.0)
		await _save("garage_%s_%d" % [id, i])
	main.screens.open("menu")

func _start() -> void:
	await main.start_drive("free")
	if main._is_open:
		main._put_car(main._places[int(a.place)].transform)
	while main.state != 3:
		await process_frame
	await _wait(0.3)

func _views(id: String) -> void:
	await _start()
	Input.action_press("dr_throttle")
	await _wait(float(a.secs))
	for v in 4:
		st.set_value("camera", v)
		main.camera.snap()
		await _wait(0.6)
		await _save("view_%s_%d" % [id, v])
	Input.action_release("dr_throttle")
	st.set_value("camera", 0)

## Steering hard at speed: lean of the body and of each camera.
func _bend(id: String) -> void:
	await _start()
	Input.action_press("dr_throttle")
	await _wait(float(a.secs))
	Input.action_release("dr_throttle")
	for v: int in [0, 3]:
		st.set_value("camera", v)
		main.camera.snap()
		Input.action_press("dr_right" if v == 0 else "dr_left", 0.7)
		await _wait(0.55)
		var b: Basis = main.car.global_basis
		print("  %s lean %.0f deg, camera roll %.0f deg" % [id, rad_to_deg(asin(b.x.y)), rad_to_deg(asin(main.camera.global_basis.x.y))])
		await _save("bend_%s_%d" % [id, v])
		Input.action_release("dr_right")
		Input.action_release("dr_left")
		await _wait(0.5)
	st.set_value("camera", 0)

func _ghost(id: String) -> void:
	await _start()
	main.set_process(false)
	main.ghost.global_transform = main.car.global_transform.translated_local(Vector3(3.2 if id == "bus" else 2.0, 0, -1.0))
	main.ghost.visible = true
	main.ghost._mat.set_shader_parameter("alpha", 0.5)
	await _wait(0.2)
	await _save("ghost_" + id)
	main.ghost.visible = false
	main.set_process(true)

func _fall(id: String) -> void:
	if not main.car.has_signal("fell"):
		return
	await _start()
	Input.action_press("dr_throttle")
	await _wait(2.5)
	Input.action_release("dr_throttle")
	st.set_value("camera", 3)
	main.car.linear_velocity = main.car.linear_velocity.rotated(Vector3.UP, 2.4)
	for i in 5:
		await _wait(0.3 if i == 0 else 0.9)
		print("  fallen ", main.car.fallen, " speed ", main.car.speed, " view ", main.camera.view)
		await _save("fall_%s_%d" % [id, i])
	st.set_value("camera", 0)

func _nitro(id: String) -> void:
	await _start()
	Input.action_press("dr_throttle")
	Input.action_press("dr_nitro")
	await _wait(1.6)
	await _save("nitro_" + id)
	Input.action_release("dr_throttle")
	Input.action_release("dr_nitro")

func _dirt(id: String) -> void:
	await _start()
	main.dirt.value = 0.9
	await _wait(0.5)
	await _save("dirt_" + id)

func _wait(t: float) -> void:
	await create_timer(t, true).timeout

func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var f := "%s/%s%s_%s_q%s_%dx%d.jpg" % [a.out, n, a.tag, a.world, a.q, img.get_width(), img.get_height()]
	img.save_jpg(f, 0.88)
	print(f.get_file(), "  draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "  tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), "  %.0f km/h" % (main.car.speed * 3.6))
