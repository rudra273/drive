extends SceneTree
## Pictures of the buggy.  tools/heavy.sh godot --resolution 1600x720 -s tests/buggy_shots.gd -- <out dir> <tier:paint:view[:flags]> ...
## views: see VIEWS; five, fiver, rival, rivalr show the rivals instead. flags: n night, b braking, r at speed (blur, flag streaming), s steered, v reversing, d dirty, w 142 km/h on the display, l low sun behind it

const VIEWS: Dictionary = {
	"f34": [Vector3(-3.6, 1.55, -5.0), Vector3(0.0, 0.95, -0.2), 40.0],
	"f34r": [Vector3(3.6, 1.55, -5.0), Vector3(0.0, 0.95, -0.2), 40.0],
	"r34": [Vector3(3.4, 1.75, 5.2), Vector3(0.0, 1.15, 0.2), 42.0],
	"r34l": [Vector3(-3.4, 1.75, 5.2), Vector3(0.0, 1.15, 0.2), 42.0],
	"side": [Vector3(-8.5, 1.3, 0.0), Vector3(0.0, 1.1, 0.0), 26.0],
	"front": [Vector3(0.0, 1.3, -6.8), Vector3(0.0, 1.0, 0.0), 30.0],
	"rear": [Vector3(0.0, 1.5, 6.8), Vector3(0.0, 1.25, 0.0), 32.0],
	"tail": [Vector3(1.6, 1.5, 4.2), Vector3(0.1, 0.95, 1.9), 42.0],
	"wheel": [Vector3(-2.7, 0.8, -2.5), Vector3(-0.9, 0.6, -1.3), 40.0],
	"nose": [Vector3(-1.5, 1.3, -4.0), Vector3(-0.1, 0.95, -1.9), 40.0],
	"flag": [Vector3(1.6, 2.4, 4.8), Vector3(-0.6, 2.4, 2.1), 34.0],
	"chase": [Vector3(0.0, 1.95, 5.6), Vector3(0.0, 1.35, -2.0), 60.0],
	"top": [Vector3(-3.2, 5.0, -3.6), Vector3(0.0, 1.0, 0.0), 40.0],
	"cockpit": [Vector3.INF, Vector3.ZERO, 62.0],
	"cockl": [Vector3.INF, Vector3(-8.0, 45.0, 0.0), 62.0],
	"cockr": [Vector3.INF, Vector3(-8.0, -45.0, 0.0), 62.0],
	"hood": [Vector3.INF, Vector3.ONE, 60.0],
	"five": [Vector3(-7.5, 3.0, -9.5), Vector3(1.0, 0.7, 1.0), 44.0],
	"fiver": [Vector3(5.5, 2.7, 11.0), Vector3(-0.8, 0.9, 0.0), 44.0],
	"rival": [Vector3(-3.6, 1.55, -5.0), Vector3(0.0, 0.95, -0.2), 40.0],
	"rivalr": [Vector3(3.4, 1.75, 5.2), Vector3(0.0, 1.15, 0.2), 42.0],
}

var buggy: BuggyVisual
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
		buggy.set_quality(int(p[0]))
		buggy.set_paint(int(p[1]))
		env.background_energy_multiplier = 0.05 if night else 1.2
		sun.light_energy = 0.05 if night else 1.9
		buggy.set_headlights(night)
		buggy.set_night(night)
		buggy.set_dirt(0.8 if "d" in flags else 0.0)
		buggy.pose_showroom(0.35 if "s" in flags else 0.0, 0.6)
		buggy._set_rear_lamps(1.0 if "b" in flags else 0.0, 1.0 if "v" in flags else 0.0)
		buggy.set_wheel_blur(1.0 if "r" in flags else 0.0)
		buggy._m_display.set_shader_parameter(&"speed", 142.0 if "w" in flags else 0.0)
		buggy._m_display.set_shader_parameter(&"rev", 0.62 if "w" in flags else 0.22)
		buggy._m_display.set_shader_parameter(&"gear", 5 if "w" in flags else 1)
		buggy._wind_to = 0.95 if "r" in flags else 0.14
		buggy._wind = buggy._wind_to
		buggy._wave = 3.0
		sun.rotation_degrees = Vector3(-9.0, 176.0, 0.0) if "l" in flags else Vector3(-42.0, -140.0, 0.0)
		sun.light_color = Color(1.0, 0.72, 0.45) if "l" in flags else Color(1.0, 0.95, 0.87)
		var crowd: bool = p[2].begins_with("five")
		var some: bool = crowd or p[2].begins_with("rival")
		var pack: Array[BuggyRival] = []
		for k: int in (5 if crowd else 1 if some else 0):
			var r: BuggyRival = (load("res://buggy/buggy_rival.tscn") as PackedScene).instantiate()
			root.add_child(r)
			r.set_look(k + (0 if crowd else int(p[1])))
			r.set_dirt(0.35 if crowd else 0.0)
			r.set_headlights(night)
			r.set_quality(int(p[0]))
			r.position = Vector3([0.0, -3.1, 3.2, -1.6, 2.0][k], 0.0, [-3.0, -0.2, 0.4, 4.6, 5.4][k]) if crowd else Vector3.ZERO
			r.rotation.y = 0.06 * k - 0.1 if crowd else 0.0
			for j: int in 90: r.pose(0.03, 25.0 if crowd or "r" in flags else 0.0, 0.12, 0.4 + k)
			pack.append(r)
		var v: Array = VIEWS[p[2]]
		cam.fov = v[2]
		if v[0] == Vector3.INF:
			var at: Marker3D = buggy.hood_eye if p[2] == "hood" else buggy.cockpit_eye
			cam.global_transform = at.global_transform
			if p[2] not in ["hood", "cockpit"]:
				cam.rotation_degrees = v[1]
		else:
			cam.look_at_from_position(v[0], v[1])
		buggy.refresh_ground_light()
		buggy.visible = not some
		for k: int in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var f: String = "%s/%s_%s_%s%s.png" % [args[0], p[0], p[1], p[2], "_" + flags if flags != "" else ""]
		root.get_texture().get_image().save_png(f)
		_counting = true
		var full: Vector3i = _stats()
		_counting = false
		buggy.visible = false
		for r: BuggyRival in pack: r.visible = false
		for k: int in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var bare: Vector3i = _stats()
		buggy.visible = true
		for r: BuggyRival in pack: r.free()
		print("%s tris %d (+%d shadow) draws %d (+%d shadow)" % [f.get_file(), full.x - bare.x, _shadow(true) - bare.z, full.y - bare.y, _shadow(false)])
	quit()


## Visible pass only: triangles, draws. z: shadow triangles.
func _stats() -> Vector3i:
	var vp: RID = root.get_viewport_rid()
	var vis: RenderingServer.ViewportRenderInfoType = RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var sh: RenderingServer.ViewportRenderInfoType = RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
	_sh_t = RenderingServer.viewport_get_render_info(vp, sh, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME) if _counting else _sh_t
	_sh_d = RenderingServer.viewport_get_render_info(vp, sh, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME) if _counting else _sh_d
	return Vector3i(RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
		RenderingServer.viewport_get_render_info(vp, vis, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), 0)

var _counting: bool = false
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
	ramp.set_color(0, Color(0.42, 0.30, 0.20))
	ramp.set_color(1, Color(0.58, 0.43, 0.30))
	nt.color_ramp = ramp
	fm.albedo_texture = nt
	fm.uv1_scale = Vector3(100.0, 100.0, 1.0)
	fm.roughness = 0.9
	floor_mesh.material_override = fm
	world.add_child(floor_mesh)
	buggy = (load("res://buggy/buggy_visual.tscn") as PackedScene).instantiate()
	world.add_child(buggy)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 500.0
	world.add_child(cam)
	cam.make_current()
