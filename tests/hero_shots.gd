extends SceneTree
## Pictures of the vehicles on the move, without buttons: for the loading screen and the icon.
## HEAVY_MAX=170 tools/heavy.sh godot --resolution 1950x900 -s tests/hero_shots.gd -- out=<dir> only=city,snow [cams=a,b,c]
## name, world, place ("" = where a race starts, a number = metres along the route), time of day, paint, vehicle, mode, seconds driven
const SHOTS := [
	["city", "city", "Old Town", 4, 0, "car", "free", 4.0], ["forest", "forest", 1900.0, 0, 0, "bike", "free", 4.0],
	["snow", "snow", "Village Square", 0, 0, "car", "free", 3.0], ["hills", "hills", "Hairpin Ghat", 0, 0, "bus", "free", 3.5],
	["desert", "desert", 300.0, 2, 0, "buggy", "free", 4.5], ["island", "island", "Palm Beach", 0, 1, "car", "free", 4.0],
	["circuit", "circuit", "", 0, 0, "formula", "race", 3.0], ["country", "country", "Village Square", 1, 0, "car", "free", 3.0],
	["sunset", "island", "Palm Beach", 2, 0, "car", "free", 4.0], ["night2", "city", "Central Avenue", 4, 0, "bike", "free", 4.0],
	["redsun", "desert", 300.0, 2, 0, "car", "free", 4.5], ["highland", "coast", 2300.0, 0, 0, "car", "free", 4.0],
]
## degrees round from the nose (minus = its left), distance and height in vehicle lengths, view angle, where the vehicle stands: right and up, parts of the picture
const CAMS := {"a": [-30.0, 1.30, 0.11, 38.0, 0.10, 0.10], "b": [30.0, 1.25, 0.09, 40.0, 0.12, 0.10], "c": [-150.0, 1.45, 0.30, 42.0, 0.10, 0.08],
	"n": [28.0, 1.5, 0.16, 38.0, 0.12, 0.03], "o": [-28.0, 1.35, 0.13, 38.0, 0.10, 0.09],
	"i": [-34.0, 2.45, 0.19, 34.0, 0.09, 0.0], "j": [32.0, 2.4, 0.13, 34.0, -0.09, 0.0], "m": [-22.0, 2.3, 0.10, 34.0, 0.07, 0.0]}
const LONG := {"car": 4.6, "bike": 2.5, "bus": 11.5, "buggy": 4.6, "formula": 5.4}
var a := {"out": "", "only": "", "cams": "a,b,c", "traffic": "1", "beams": "1"}

func _initialize() -> void:
	for s in OS.get_cmdline_user_args(): a[s.get_slice("=", 0)] = s.get_slice("=", 1)
	_run.call_deferred()

func _run() -> void:
	var st := root.get_node("Settings")
	st.use_profile("heroshots")
	st.set_values({"quality": 2, "show_fps": false, "seen_help": true, "welcomed": true, "camera": 0, "paint": 0, "master_vol": 0.0, "prepare": "menu", "world_loading": "", "vehicle": "car", "world": "country", "race_level": 1, "traffic": a.traffic == "1", "keep_clean": true})
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.always_on_top = true
	root.add_child(main)
	current_scene = main
	while main.state != 1: await process_frame
	var dev: Node
	for c in main.get_children():
		if c.has_method("mark"): dev = c
	main.quality.active = false
	main.quality.set_process(false)
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_4X
	dev._auto = {"spots": 0}
	var eye := Camera3D.new()
	eye.far = 12000.0
	eye.near = 0.1
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(eye)
	var lamp := OmniLight3D.new() # a photographer's light, at night only
	lamp.light_energy = 3.5
	lamp.light_color = Color(1.0, 0.93, 0.84)
	lamp.omni_attenuation = 0.7
	lamp.visible = false
	root.add_child(lamp)
	for q: Array in SHOTS:
		if not q[0] in (a.only as String).split(","): continue
		if main.state != 1: main.to_menu()
		if main.world_id != q[1]: await main.switch_world(q[1])
		if main.vehicle.id != q[5]: await main.select_vehicle(q[5])
		main._set_time(q[3])
		await main.start_drive(q[6])
		while main.state != 3: await process_frame
		main._set_time(q[3])
		main.visual.set_paint(q[4])
		if q[6] != "race":
			var s := 0.0
			if q[2] is float: s = q[2]
			for pl in main.world.places():
				if q[2] is String and pl.name == q[2]: s = main.world.track_position((pl.transform as Transform3D).origin).s
			main._put_car(main.world.respawn_transform(s))
			main._s = s
		main.camera.snap()
		var until := Time.get_ticks_msec() + int(float(q[7]) * 1000.0)
		while Time.get_ticks_msec() < until:
			await physics_frame
			main._s = main.world.track_position(main.car.global_position).s
		for u: CanvasItem in [main.hud, main.touch, main.screens]: u.visible = false
		for k: String in (a.cams as String).split(","):
			var c: Array = CAMS[k]
			var l: float = LONG[q[5]]
			main.traffic._camera = eye
			eye.fov = c[3]
			var tall := 2.0 * tan(deg_to_rad(c[3]) * 0.5) * l * float(c[1])
			eye.v_offset = -tall * float(c[5])
			eye.h_offset = -tall * root.size.aspect() * float(c[4])
			lamp.visible = int(q[3]) == 4
			for b: Light3D in main.visual.find_children("*", "SpotLight3D", true, false): # their edge on the road in front of the lens
				if a.beams == "0": b.visible = false
			lamp.omni_range = l * 3.0
			for i in 14:
				await process_frame
				var x: Transform3D = main.car.get_global_transform_interpolated()
				var f := -x.basis.z
				f.y = 0.0
				f = f.normalized()
				var h := l * 0.13 if q[5] != "bus" and q[5] != "bike" else l * 0.14 if q[5] == "bus" else 0.7
				var to := x.origin + Vector3.UP * h
				var p := x.origin + f.rotated(Vector3.UP, -deg_to_rad(c[0])) * l * float(c[1]) + Vector3.UP * (l * float(c[2]) + 0.15)
				eye.global_transform = Transform3D(Basis.IDENTITY, p).looking_at(to)
				eye.make_current()
				lamp.global_position = p + Vector3.UP * l * 0.55 + f * l * 0.1
			RenderingServer.force_draw()
			root.get_texture().get_image().save_png("%s/%s_%s.png" % [a.out, q[0], k])
			main.traffic._camera = main.camera
			print("SHOT ", q[0], k, " v ", main.car.speed)
		main.camera.make_current()
		for u: CanvasItem in [main.hud, main.touch, main.screens]: u.visible = true
	quit()
