extends SceneTree
## Turntable shots of the car.  tools/heavy.sh godot --resolution 1600x720 -s tests/car_shots.gd -- <out dir> <tier:paint:view[:flags]> ...
## views: see VIEWS. flags: n night, b braking, r wheels blurred + rolling, s steered, z bare sky (no floor), v reversing

const VIEWS: Dictionary = {
	"f34": [Vector3(-3.5, 1.15, -4.6), Vector3(0.0, 0.5, -0.15), 34.0],
	"r34": [Vector3(3.5, 1.45, 4.6), Vector3(0.0, 0.55, 0.1), 34.0],
	"side": [Vector3(-7.2, 0.85, 0.0), Vector3(0.0, 0.55, -0.1), 34.0],
	"front": [Vector3(0.0, 0.75, -6.2), Vector3(0.0, 0.55, 0.0), 30.0],
	"rear": [Vector3(0.0, 1.0, 6.2), Vector3(0.0, 0.58, 0.0), 30.0],
	"wheel": [Vector3(-2.45, 0.55, -1.75), Vector3(-0.9, 0.38, -1.4), 40.0],
	"rwheel": [Vector3(2.45, 0.5, 1.1), Vector3(0.9, 0.38, 1.4), 40.0],
	"chase": [Vector3(0.0, 1.95, 6.3), Vector3(0.0, 0.85, 0.0), 55.0],
	"top": [Vector3(-2.2, 4.6, -3.2), Vector3(0.0, 0.4, 0.0), 40.0],
	"lamp": [Vector3(-1.1, 0.95, -3.4), Vector3(-0.55, 0.62, -2.1), 40.0],
	"tail": [Vector3(1.2, 1.25, 3.2), Vector3(0.5, 0.9, 1.6), 40.0],
	"near": [Vector3(0.0, 1.55, 4.6), Vector3(0.0, 0.62, 1.0), 40.0],
	"rtop": [Vector3(0.0, 1.9, 3.9), Vector3(0.0, 0.9, 1.4), 34.0],
	"plate": [Vector3(0.35, 0.55, 3.2), Vector3(0.0, 0.33, 1.9), 34.0],
	"inside": [Vector3(-1.9, 1.35, -1.6), Vector3(0.0, 0.75, 0.0), 40.0],
	"cockpit": [Vector3.INF, Vector3.ZERO, 56.0],
	"cockl": [Vector3.INF, Vector3(0.0, 60.0, 0.0), 68.0],
	"cockd": [Vector3.INF, Vector3(-28.0, 0.0, 0.0), 45.0],
	"hood": [Vector3.INF, Vector3.ONE, 62.0],
	"far": [Vector3(-9.0, 3.0, -16.0), Vector3(0.0, 0.5, 0.0), 40.0],
}

var car: CarVisual
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var floor_mesh: MeshInstance3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2 or not DirAccess.dir_exists_absolute(args[0]):
		return _bad("usage: -- <existing out dir> <tier:paint:view[:flags[:hidden nodes]]> ...")
	for i: int in range(1, args.size()):
		var q: PackedStringArray = args[i].split(":")
		if q.size() < 3 or not q[0].is_valid_int() or not q[1].is_valid_int() or not VIEWS.has(q[2]):
			return _bad("bad shot '%s'; views: %s" % [args[i], ", ".join(PackedStringArray(VIEWS.keys()))])
	var out: String = args[0]
	create_timer(120.0).timeout.connect(quit.bind(3))      # never hold the render queue
	_stage()
	await process_frame
	for i: int in range(1, args.size()):
		var p: PackedStringArray = args[i].split(":")
		var flags: String = p[3] if p.size() > 3 else ""
		car.set_quality(int(p[0]))
		car.set_paint(int(p[1]))
		var night: bool = "n" in flags
		env.background_energy_multiplier = 0.06 if night else 1.2
		sun.light_energy = 0.06 if night else 1.9
		car.set_headlights(night)
		car.pose_showroom(0.35 if "s" in flags else 0.0, 0.6, 1.0 if "b" in flags else 0.0)
		car._set_rear_lamps(1.0 if "b" in flags else 0.0, 1.0 if "v" in flags else 0.0)
		car.set_wheel_blur(1.0 if "r" in flags else 0.0)
		floor_mesh.visible = "z" not in flags
		for c: Node in car.get_children():        # 5th field: comma list of child nodes to hide
			if c is MeshInstance3D and p.size() > 4:
				(c as MeshInstance3D).transparency = 0.0
				(c as Node3D).visible = c.name not in p[4].split(",") and c.name not in ["Cockpit", "Flares"]
		var v: Array = VIEWS[p[2]]
		cam.fov = v[2]
		if v[0] == Vector3.INF:
			var at: Marker3D = car.hood_eye if p[2] == "hood" else car.cockpit_eye
			cam.global_transform = at.global_transform
			if p[2] != "hood":
				cam.rotation_degrees = v[1]
		else:
			cam.look_at_from_position(v[0], v[1])
		car.refresh_ground_light()
		for k: int in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var f: String = "%s/%s_%s_%s%s.png" % [out, p[0], p[1], p[2], ("_" + flags if flags != "" else "") + ("_h%d" % i if p.size() > 4 else "")]
		root.get_texture().get_image().save_png(f)
		var with_car: Vector2i = _stats()
		car.visible = false
		for k: int in 4:
			await process_frame
		var bare: Vector2i = _stats()
		car.visible = true
		print("%s car tris %d draws %d (shadow pass included)" % [f.get_file(), with_car.x - bare.x, with_car.y - bare.y])
	quit()


func _bad(msg: String) -> void:
	printerr(msg)
	quit(2)


func _stats() -> Vector2i:
	return Vector2i(int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)),
		int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)))


func _stage() -> void:
	var world: Node3D = Node3D.new()
	root.add_child(world)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky: Sky = Sky.new()
	var pm: PanoramaSkyMaterial = PanoramaSkyMaterial.new()
	pm.panorama = load("res://car/test/sky_1k.hdr")
	sky.sky_material = pm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 8.0
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -140.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	world.add_child(sun)
	floor_mesh = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(120.0, 120.0)
	floor_mesh.mesh = plane
	var fm: StandardMaterial3D = StandardMaterial3D.new()
	var nt: NoiseTexture2D = NoiseTexture2D.new()
	nt.width = 512
	nt.height = 512
	nt.seamless = true
	nt.generate_mipmaps = true
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.frequency = 0.09
	nt.noise = noise
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, Color(0.13, 0.13, 0.135))
	ramp.set_color(1, Color(0.24, 0.24, 0.24))
	nt.color_ramp = ramp
	fm.albedo_texture = nt
	fm.uv1_scale = Vector3(60.0, 60.0, 1.0)
	fm.roughness = 0.9
	floor_mesh.material_override = fm
	world.add_child(floor_mesh)
	car = (load("res://car/car_visual.tscn") as PackedScene).instantiate()
	world.add_child(car)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 500.0
	world.add_child(cam)
	cam.make_current()
