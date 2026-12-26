extends SceneTree
## Turntable shots of the motorcycle.  HEAVY_MAX=300 tools/heavy.sh godot --resolution 1600x720 -s tests/bike_visual_shots.gd -- <out dir> <tier:paint:view[:flags]> ...
## views: see VIEWS. flags: n night, b braking, r wheels blurred, s steered, m normal riding pose, w waiting with a foot down, t tuck, u sit up, l lean right 45 degrees with the
## rider's weight in, d dirty

const VIEWS: Dictionary = {
	"f34": [Vector3(-2.1, 1.15, -2.7), Vector3(0.0, 0.74, 0.0), 34.0],
	"r34": [Vector3(2.1, 1.35, 2.7), Vector3(0.0, 0.76, 0.0), 34.0],
	"side": [Vector3(-4.2, 0.95, 0.0), Vector3(0.0, 0.78, 0.0), 26.0],
	"right": [Vector3(4.2, 0.95, 0.0), Vector3(0.0, 0.78, 0.0), 26.0],
	"front": [Vector3(0.0, 0.95, -4.4), Vector3(0.0, 0.78, 0.0), 26.0],
	"rear": [Vector3(0.0, 1.15, 4.4), Vector3(0.0, 0.78, 0.0), 26.0],
	"chase": [Vector3(0.0, 1.62, 5.3), Vector3(0.0, 1.17, -3.0), 50.0],
	"near": [Vector3(0.35, 1.75, 2.6), Vector3(0.0, 0.95, 0.0), 40.0],
	"nose": [Vector3(-0.9, 1.05, -1.9), Vector3(0.0, 0.80, -0.5), 34.0],
	"hand": [Vector3(0.75, 1.15, -0.95), Vector3(0.24, 0.90, -0.32), 34.0],
	"engine": [Vector3(1.7, 0.6, 0.1), Vector3(0.0, 0.50, 0.1), 34.0],
	"helmet": [Vector3(-0.9, 1.50, -1.1), Vector3(0.0, 1.35, -0.1), 34.0],
	"back": [Vector3(-0.7, 1.75, 1.5), Vector3(0.0, 1.10, 0.1), 40.0],
	"top": [Vector3(-0.8, 3.4, -0.6), Vector3(0.0, 0.8, 0.0), 36.0],
	"cockpit": [Vector3.INF, Vector3.ZERO, 56.0],
	"hood": [Vector3.INF, Vector3.ONE, 56.0],
}

var bike: BikeVisual
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2 or not DirAccess.dir_exists_absolute(args[0]):
		printerr("usage: -- <existing out dir> <tier:paint:view[:flags]> ...")
		return quit(2)
	create_timer(200.0).timeout.connect(quit.bind(3))      # never hold the render queue
	_stage()
	await process_frame
	for i: int in range(1, args.size()):
		var p: PackedStringArray = args[i].split(":")
		var flags: String = p[3] if p.size() > 3 else ""
		bike.set_quality(int(p[0]))
		bike.set_paint(int(p[1]))
		var night: bool = "n" in flags
		env.background_energy_multiplier = 0.06 if night else 1.2
		sun.light_energy = 0.06 if night else 1.9
		bike.set_headlights(night)
		bike.set_night(night)
		bike.set_dirt(0.8 if "d" in flags else 0.0)
		bike.transform = Transform3D.IDENTITY
		bike.pose_showroom(0.35 if "s" in flags else 0.0, 0.35, 1.0 if "b" in flags else 0.0)
		if "l" in flags:
			bike.transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(-45.0)), Vector3(0.0, -0.02, 0.0))
			bike.pose_rider(0.1, 0.0, 1.0, 0.35, 0.0)
		elif "t" in flags:
			bike.pose_rider(1.0, 0.0, 0.0, 0.0, 0.0)
		elif "u" in flags:
			bike.pose_rider(0.0, 1.0, 0.0, 0.0, 0.0)
		elif "w" in flags:
			bike.pose_rider(0.0, 0.55, 0.0, 0.0, 1.0)
		elif "m" in flags:
			bike.pose_rider(0.0, 0.0, 0.0, 0.0, 0.0)
		bike.set_wheel_blur(1.0 if "r" in flags else 0.0)
		var v: Array = VIEWS[p[2]]
		cam.fov = v[2]
		if v[0] == Vector3.INF:
			cam.global_transform = (bike.hood_eye if p[2] == "hood" else bike.cockpit_eye).global_transform
		else:
			cam.look_at_from_position(v[0], v[1])
		bike.refresh_ground_light()
		for k: int in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var f: String = "%s/%s_%s_%s%s.png" % [args[0], p[0], p[1], p[2], "_" + flags if flags != "" else ""]
		root.get_texture().get_image().save_png(f)
		var full: Vector2i = _stats()
		bike.visible = false
		for k: int in 4:
			await process_frame
		var bare: Vector2i = _stats()
		bike.visible = true
		print("%s bike tris %d draws %d (shadow pass included)" % [f.get_file(), full.x - bare.x, full.y - bare.y])
	quit()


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
	sun.directional_shadow_max_distance = 30.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	world.add_child(sun)
	var ground: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(120.0, 120.0)
	ground.mesh = plane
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
	ground.material_override = fm
	world.add_child(ground)
	bike = (load("res://bike/bike_visual.tscn") as PackedScene).instantiate()
	world.add_child(bike)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 500.0
	world.add_child(cam)
	cam.make_current()
