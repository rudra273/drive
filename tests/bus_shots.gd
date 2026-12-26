extends SceneTree
## Pictures of the bus.  tools/heavy.sh godot --resolution 1600x720 -s tests/bus_shots.gd -- <out dir> <tier:paint:view[:flags]> ...
## views: see VIEWS. flags: n night, b braking, r wheels blurred, s steered, v reversing, i left indicator, d dirty, w at 72 km/h on the display

const VIEWS: Dictionary = {
	"f34": [Vector3(-7.2, 1.9, -11.2), Vector3(0.0, 1.45, -0.9), 34.0],
	"f34r": [Vector3(7.4, 2.0, -11.0), Vector3(0.0, 1.45, -0.9), 34.0],
	"r34": [Vector3(7.2, 2.3, 11.4), Vector3(0.0, 1.45, 0.9), 34.0],
	"r34l": [Vector3(-7.2, 2.3, 11.4), Vector3(0.0, 1.45, 0.9), 34.0],
	"side": [Vector3(-17.0, 1.6, 0.0), Vector3(0.0, 1.5, 0.0), 24.0],
	"sider": [Vector3(17.0, 1.6, 0.0), Vector3(0.0, 1.5, 0.0), 24.0],
	"front": [Vector3(0.0, 1.6, -13.5), Vector3(0.0, 1.55, 0.0), 24.0],
	"rear": [Vector3(0.0, 1.8, 13.5), Vector3(0.0, 1.55, 0.0), 24.0],
	"wheel": [Vector3(-3.3, 0.8, -4.2), Vector3(-1.0, 0.55, -2.8), 34.0],
	"rwheel": [Vector3(-3.3, 0.8, 1.6), Vector3(-1.0, 0.55, 2.8), 34.0],
	"lamp": [Vector3(-2.2, 1.2, -7.6), Vector3(-0.5, 0.9, -5.0), 36.0],
	"tail": [Vector3(2.4, 1.7, 8.0), Vector3(0.6, 1.4, 5.2), 38.0],
	"door": [Vector3(5.2, 1.7, -6.4), Vector3(1.0, 1.4, -3.6), 38.0],
	"board": [Vector3(0.6, 2.5, -7.6), Vector3(0.0, 2.3, -5.0), 34.0],
	"chase": [Vector3(0.0, 4.3, 12.5), Vector3(0.0, 1.9, -2.0), 50.0],
	"top": [Vector3(-6.0, 9.0, -9.0), Vector3(0.0, 1.5, 0.0), 40.0],
	"cockpit": [Vector3.INF, Vector3.ZERO, 56.0],
	"cockl": [Vector3.INF, Vector3(-8.0, 45.0, 0.0), 60.0],
	"cockr": [Vector3.INF, Vector3(-8.0, -50.0, 0.0), 60.0],
	"cockd": [Vector3.INF, Vector3(-32.0, 0.0, 0.0), 50.0],
	"cockb": [Vector3.INF, Vector3(-8.0, 180.0, 0.0), 60.0],
	"hood": [Vector3.INF, Vector3.ONE, 58.0],
}

var bus: BusVisual
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 2 or not DirAccess.dir_exists_absolute(args[0]):
		printerr("usage: -- <existing out dir> <tier:paint:view[:flags]> ...")
		quit(2)
		return
	create_timer(150.0).timeout.connect(quit.bind(3))      # never hold the render queue
	_stage()
	await process_frame
	for i: int in range(1, args.size()):
		var p: PackedStringArray = args[i].split(":")
		var flags: String = p[3] if p.size() > 3 else ""
		var night: bool = "n" in flags
		bus.set_quality(int(p[0]))
		bus.set_paint(int(p[1]))
		bus.set_destination(int(p[1]) * 2 + 1)
		env.background_energy_multiplier = 0.05 if night else 1.2
		sun.light_energy = 0.05 if night else 1.9
		bus.set_headlights(night)
		bus.set_night(night)
		bus.set_dirt(0.8 if "d" in flags else 0.0)
		bus.pose_showroom(0.35 if "s" in flags else 0.0, 0.6)
		bus._set_rear_lamps(1.0 if "b" in flags else 0.0, 1.0 if "v" in flags else 0.0)
		bus._show_blink(Vector2(1.0, 0.0) if "i" in flags else Vector2.ZERO)
		bus.set_wheel_blur(1.0 if "r" in flags else 0.0)
		bus._m_display.set_shader_parameter(&"speed", 72.0 if "w" in flags else 0.0)
		bus._m_display.set_shader_parameter(&"rev", 0.55 if "w" in flags else 0.22)
		var v: Array = VIEWS[p[2]]
		cam.fov = v[2]
		if v[0] == Vector3.INF:
			var at: Marker3D = bus.hood_eye if p[2] == "hood" else bus.cockpit_eye
			cam.global_transform = at.global_transform
			if p[2] not in ["hood", "cockpit"]:
				cam.rotation_degrees = v[1]
		else:
			cam.look_at_from_position(v[0], v[1])
		bus.refresh_ground_light()
		for k: int in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var f: String = "%s/%s_%s_%s%s.png" % [args[0], p[0], p[1], p[2], "_" + flags if flags != "" else ""]
		root.get_texture().get_image().save_png(f)
		var full: Vector3i = _stats()
		bus.visible = false
		for k: int in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var bare: Vector3i = _stats()
		bus.visible = true
		print("%s bus tris %d (+%d shadow) draws %d (+%d shadow)" % [f.get_file(), full.x - bare.x, _shadow(true) - bare.z, full.y - bare.y, _shadow(false)])
	quit()


## Visible pass only: triangles, draws. z: shadow triangles.
func _stats() -> Vector3i:
	var vp: RID = root.get_viewport_rid()
	var vis: RenderingServer.ViewportRenderInfoType = RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var sh: RenderingServer.ViewportRenderInfoType = RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
	_sh_t = RenderingServer.viewport_get_render_info(vp, sh, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) if bus.visible else _sh_t
	_sh_d = RenderingServer.viewport_get_render_info(vp, sh, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME) if bus.visible else _sh_d
	return Vector3i(RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), 0)

var _sh_t: int = 0
var _sh_d: int = 0

func _shadow(tris: bool) -> int:
	return _sh_t if tris else _sh_d


func _stage() -> void:
	var world: Node3D = Node3D.new()
	root.add_child(world)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var pm: PanoramaSkyMaterial = PanoramaSkyMaterial.new()
	pm.panorama = load("res://car/test/sky_1k.hdr")
	env.sky = Sky.new()
	env.sky.sky_material = pm
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_white = 8.0
	env.glow_enabled = true
	env.glow_intensity = 0.4
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -140.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 50.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	world.add_child(sun)
	var floor_mesh: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(200.0, 200.0)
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
	fm.uv1_scale = Vector3(100.0, 100.0, 1.0)
	fm.roughness = 0.9
	floor_mesh.material_override = fm
	world.add_child(floor_mesh)
	bus = (load("res://bus/bus_visual.tscn") as PackedScene).instantiate()
	world.add_child(bus)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 500.0
	world.add_child(cam)
	cam.make_current()
