extends SceneTree
## Fixed views of shadows, cliffs, trees, smoke and dust, for before/after comparison.
## tools/heavy.sh godot --resolution 1600x900 -s tests/gfx_shots.gd -- out=<dir> [q=2] [only=smoke,cliff]
## name, metres along lap, time, camera offset (right, up, back), look offset, fov, action
const SHOTS := [
	["shadow_sunset", 1010.0, 2, Vector3(2.8, 1.7, 4.6), Vector3(0, 0.3, 0), 45.0, ""],
	["shadow_golden", 1010.0, 1, Vector3(-3.2, 1.6, 4.2), Vector3(0, 0.3, 0), 45.0, ""],
	["shadow_trees", 3850.0, 0, Vector3(0, 2.0, 6.5), Vector3(0, 0.8, -12), 60.0, ""],
	["cliff_viaduct", 1830.0, 0, Vector3(0, 6.0, 0), Vector3(60, 0, -200), 40.0, ""],
	["cliff_road", 3850.0, 0, Vector3(-2, 2.0, 0), Vector3(14, 4, -30), 55.0, ""],
	["trees_golden", 6080.0, 1, Vector3(0, 2.0, 6.5), Vector3(0, 2.5, -20), 60.0, ""],
	["trees_far", 3515.0, 0, Vector3(0, 3.0, 6.5), Vector3(0, 6.0, -30), 40.0, ""],
	["smoke", 300.0, 0, Vector3(4.2, 1.5, 6.4), Vector3(0, 0.7, 1.0), 50.0, "smoke"],
	["dust", 300.0, 1, Vector3(4.2, 1.8, 8.4), Vector3(0, 0.7, 2.0), 50.0, "dust"],
]
var out := "user://"
var only := PackedStringArray()
var q := 2

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="): out = a.substr(4)
		elif a.begins_with("only="): only = a.substr(5).split(",")
		elif a.begins_with("q="): q = a.substr(2).to_int()
	_run.call_deferred()

func _run() -> void:
	var st := root.get_node("Settings")
	st.use_profile("store")
	for k: Array in [["quality", q], ["show_fps", false], ["paint", 0], ["time", 0], ["master_vol", 0.0]]:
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
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.near = 0.1
	cam.far = main.camera.far
	for s: Array in SHOTS:
		var hit := only.is_empty()
		for o in only:
			if (s[0] as String).begins_with(o): hit = true
		if not hit: continue
		main._set_time(s[2])
		var x: Transform3D = main.world.respawn_transform(s[1])
		main.car.reset_to(x)
		main._s = s[1]
		main.effects.clear()
		cam.fov = s[5]
		cam.global_position = x * (s[3] as Vector3)
		cam.look_at(x * (s[4] as Vector3))
		cam.make_current()
		await create_timer(1.2).timeout
		cam.make_current()
		if s[6] != "":
			await _emit(main.effects, x, s[6] == "dust")
		await process_frame
		await process_frame
		RenderingServer.force_draw()
		var im := root.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		im.save_png("%s/%s_%s.png" % [out, s[0], q])
		print(s[0], " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	quit()

## Feeds the real puff pool from the rear wheels as if the car were sliding or running off road.
func _emit(fx: Node, x: Transform3D, dust: bool) -> void:
	seed(3)
	var back := x.basis.z
	for i in 80:
		if i % 2 == 0:
			for side: float in [-0.85, 0.85]:
				var at := x * Vector3(side, 0.1, 1.3)
				if fx.has_method("emit_wheel"):
					fx.emit_wheel(at, back * 4.0, 2.0, 24.0, 2 if dust else 0)
				elif dust:
					fx._puff(at, back * 4.0 + Vector3(randf_range(-0.6, 0.6), randf_range(0.5, 1.2), randf_range(-0.6, 0.6)), randf_range(0.7, 1.3), 0.5, 2.3, Color(Color("a3937c"), 0.62))
				else:
					fx._puff(at, back * 4.0 + Vector3(randf_range(-0.6, 0.6), randf_range(0.5, 1.2), randf_range(-0.6, 0.6)), randf_range(0.9, 1.7), 0.45, 2.5, Color(0.93, 0.94, 0.95, 0.5))
		await physics_frame
