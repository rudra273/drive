extends SceneTree
## Renders the key art for the store icon and banner from the real game.
## tools/heavy.sh godot --resolution 2048x1000 -s tests/store_art.gd -- out=<dir> mode=scout|icon|banner
## s along lap, time, paint, camera offset from car (right, up, back; negative back = in front), look offset, fov
const SCOUT := [
	[60.0, 1, 0, Vector3(2.6, 0.75, -4.9), Vector3(-0.2, 0.5, 0), 38.0], [60.0, 2, 0, Vector3(-2.6, 0.75, -4.9), Vector3(0.2, 0.5, 0), 38.0],
	[1010.0, 2, 0, Vector3(-2.6, 0.7, -4.9), Vector3(0, 0.5, 0), 38.0], [1010.0, 1, 0, Vector3(2.6, 0.7, -4.9), Vector3(0, 0.5, 0), 38.0],
	[1830.0, 0, 0, Vector3(2.6, 0.7, -4.9), Vector3(0, 0.5, 0), 38.0], [1830.0, 1, 0, Vector3(-2.6, 0.7, -4.9), Vector3(0, 0.5, 0), 38.0],
	[3850.0, 0, 0, Vector3(2.6, 0.7, -4.9), Vector3(0, 0.5, 0), 38.0], [500.0, 0, 0, Vector3(-2.6, 0.7, -4.9), Vector3(0, 0.5, 0), 38.0],
]
const ICON := [
	[1010.0, 0, 0, Vector3(2.5, 0.55, -5.4), Vector3(-0.35, 0.8, 0), 57.0], [1010.0, 0, 8, Vector3(2.5, 0.55, -5.4), Vector3(-0.35, 0.8, 0), 57.0],
]
const BANNER := [
	[1010.0, 1, 0, Vector3(2.7, 0.75, -5.6), Vector3(1.35, 0.85, 0), 38.0], [60.0, 1, 0, Vector3(2.7, 0.75, -5.6), Vector3(1.35, 0.85, 0), 38.0],
	[1010.0, 0, 0, Vector3(2.7, 0.75, -5.6), Vector3(1.35, 0.85, 0), 38.0],
]
var out := "user://"
var mode := "scout"

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): out = a.substr(4)
		elif a.begins_with("mode="): mode = a.substr(5)
	_run.call_deferred()

func _run() -> void:
	var st := root.get_node("Settings")
	st.use_profile("store")
	for k: Array in [["quality", 2], ["show_fps", false], ["paint", 0], ["time", 0], ["master_vol", 0.0]]:
		st.set_value(k[0], k[1])
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.always_on_top = true
	root.add_child(main)
	current_scene = main
	var t0 := Time.get_ticks_msec()
	while main.state != 1:
		await process_frame
		if Time.get_ticks_msec() - t0 > 40000:
			print("FAIL: menu never opened")
			quit(1)
			return
	for c in main.get_children():
		if c is CanvasLayer: c.visible = false
	main.quality.active = false
	main.quality.set_process(false)
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_8X
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.near = 0.1
	cam.far = main.camera.far
	var i := 0
	for q: Array in {"scout": SCOUT, "icon": ICON, "banner": BANNER}[mode]:
		main._set_time(q[1])
		main.visual.set_paint(q[2])
		main.visual.set_headlights(true)
		var x: Transform3D = main.world.respawn_transform(q[0])
		main.car.reset_to(x)
		main._s = q[0]
		cam.fov = q[5]
		cam.global_position = x * (q[3] as Vector3)
		cam.look_at(x * (q[4] as Vector3))
		cam.make_current()
		await create_timer(1.6).timeout
		cam.make_current()
		await process_frame
		await process_frame
		RenderingServer.force_draw()
		var im := root.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.save_png("%s/%s_%d.png" % [out, mode, i])
		print(mode, i, " ", im.get_size())
		i += 1
	quit()
