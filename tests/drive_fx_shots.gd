extends SceneTree
## Pictures of car dirt, dust trails, nitro and the driving controls, taken in the real game with its own settings profile.
## tools/heavy.sh godot --resolution 1600x720 -s tests/drive_fx_shots.gd -- out=<dir> world=desert q=2 time=1 place=0 shots=dirt,dust,nitro,hud [control=wheel] [manual=1] [tag=x]
var a := {"out": "user://", "world": "desert", "q": "2", "time": "1", "place": "0", "shots": "dirt", "control": "wheel", "manual": "0", "tag": "", "paint": "0", "secs": "4.0", "cam": "0"}
var main: Node
var st: Node
var cam := Camera3D.new()

func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		a[s.get_slice("=", 0)] = s.get_slice("=", 1)
	_run.call_deferred()

func _run() -> void:
	st = root.get_node("Settings")
	st.use_profile("fxshots")
	for k: Array in [["quality", int(a.q)], ["paint", int(a.paint)], ["world", a.world], ["world_loading", ""], ["control", a.control], ["auto_gears", a.manual == "0"], ["master_vol", 0.0], ["camera", int(a.cam)], ["camera_shake", true], ["keep_clean", false]]:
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
	root.add_child(cam)
	cam.near = 0.1
	cam.far = main.camera.far
	for s: String in (a.shots as String).split(","):
		await call("_" + s)
	quit()

func _start(place: int) -> void:
	await main.start_drive("free")
	if place >= 0 and main._is_open:
		main._put_car(main._places[place].transform)
	while main.state != 3:
		await process_frame
	await _wait(0.4)

## Clean, part and full, from the rear quarter and the front quarter.
func _dirt() -> void:
	await _start(int(a.place))
	main.set_process(false)
	main.hud.visible = false
	main.touch.visible = false
	for d: float in [0.0, 0.3, 0.65, 1.0]:
		main.visual.set_dirt(d)
		for v: Array in [["rear", Vector3(3.3, 1.5, 4.6)], ["front", Vector3(-3.6, 1.2, -4.4)]]:
			_look(v[1], Vector3(0, 0.5, 0), 38.0)
			await _wait(0.15)
			await _save("dirt_%s_%02d" % [v[0], int(d * 100.0)])
	main.visual.set_dirt(0.0)
	main.set_process(true)

## Straight run on loose ground: chase view, then from outside with the sun behind the trail.
func _dust() -> void:
	await _start(int(a.place))
	var sun: Vector3 = main.world.sun.global_basis.z
	var flat := Vector3(sun.x, 0, sun.z).normalized()
	# Drive across the sun, then the outside camera looks into it.
	var dir := flat.cross(Vector3.UP)
	if a.has("yaw"): dir = Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(float(a.yaw)))
	var p: Vector3 = main.car.global_position + Vector3(float(a.get("dx", "0")), 0, float(a.get("dz", "0")))
	if main.world.has_method("terrain_height"): p.y = main.world.terrain_height(p) + 0.1
	main._put_car(Transform3D(Basis.looking_at(dir), p))
	Input.action_press("dr_throttle")
	await _wait(float(a.secs))
	print("speed ", main.car.speed, " surface ", main.car.wheels[2].surface, " puffs ", main.effects._alive)
	await _save("dust_chase")
	main.hud.visible = false
	main.touch.visible = false
	var c: Transform3D = main.car.global_transform
	cam.global_position = c.origin - flat * 13.0 + dir * 9.0 + Vector3.UP * 1.6
	cam.fov = 55.0
	cam.look_at(c.origin + dir * 4.0 + Vector3.UP * 1.0)
	cam.make_current()
	await _wait(0.75)
	await _save("dust_sun")
	main.camera.make_current()
	Input.action_press("dr_handbrake")
	Input.action_press("dr_right")
	await _wait(0.9)
	await _save("dust_slide")
	for k: String in ["dr_throttle", "dr_handbrake", "dr_right"]:
		Input.action_release(k)

## Sand blowing over the road, three frames apart in time.
func _drift() -> void:
	await _start(int(a.place))
	main.hud.visible = false
	main.touch.visible = false
	main.camera.make_current()
	await _wait(2.5)
	await _save("drift_1")
	await _wait(0.5)
	await _save("drift_2")

func _nitro() -> void:
	await _start(int(a.place))
	main.camera.make_current()
	Input.action_press("dr_nitro")
	await _wait(1.6)
	print("nitro ", main.car.nitro_active, " level ", main.car.nitro_level, " speed ", main.car.speed)
	await _save("nitro_chase")
	main.hud.visible = false
	main.touch.visible = false
	main.car.nitro_level = 1.0
	for v: Array in [["side", Vector3(3.6, 0.9, 4.2), Vector3(0.0, 0.4, 1.9)], ["back", Vector3(0.5, 0.75, 4.6), Vector3(0, 0.4, 1.0)]]:
		for i in 6:
			_look(v[1], v[2], 45.0)
			await process_frame
		main.car.nitro_level = 1.0
		await _save("nitro_" + v[0])
	Input.action_release("dr_nitro")
	main.camera.make_current()

func _hud() -> void:
	await _start(int(a.place))
	Input.action_press("dr_throttle")
	await _wait(1.0)
	Input.action_release("dr_throttle")
	main.car.nitro_level = 0.62
	await _wait(0.2)
	await _save("hud_" + str(a.control) + ("_manual" if a.manual == "1" else ""))

func _keys() -> void:
	main.force_touch = false
	await _start(int(a.place))
	main.car.nitro_level = 0.62
	await _wait(0.2)
	await _save("hud_keys")
	main.force_touch = true

func _settings() -> void:
	main.screens.open("settings")
	main.screens.show_tab("Display")
	await _wait(0.2)
	await _save("settings")
	main.screens.go_back()

func _look(from: Vector3, at: Vector3, f: float) -> void:
	var x: Transform3D = main.car.get_global_transform_interpolated()
	cam.global_position = x * from
	cam.look_at(x * at)
	cam.fov = f
	cam.make_current()

func _wait(t: float) -> void:
	await create_timer(t, true).timeout

func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var f := "%s/%s%s_q%s_%dx%d.png" % [a.out, n, a.tag, a.q, img.get_width(), img.get_height()]
	img.save_png(f)
	print(f.get_file(), "  draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "  tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
