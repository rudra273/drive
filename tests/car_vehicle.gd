extends SceneTree
## CarVisual riding on the real Vehicle over a flat pad.  tools/heavy.sh godot --resolution 1600x720 -s tests/car_vehicle.gd -- <out dir>
## Prints wheel/ground/arch numbers and saves shots at rest, launching, cornering, braking and reversing.

const Stage: Script = preload("res://tests/car_shots.gd")

var car: CarVisual
var v: Vehicle
var cam: Camera3D
var out: String


func _initialize() -> void:
	_run.call_deferred()


func _process(delta: float) -> bool:
	if car != null and v != null and car.is_node_ready():
		car.update_from(v, delta)
	return false


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[0]):
		printerr("usage: -- <existing out dir>")
		quit(2)
		return
	out = args[0]
	create_timer(60.0).timeout.connect(quit.bind(3))
	var world: Node3D = Node3D.new()
	root.add_child(world)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.set_meta(&"surface", 0)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(4000.0, 2.0, 4000.0)
	cs.shape = box
	cs.position.y = -1.0
	body.add_child(cs)
	var fl: MeshInstance3D = MeshInstance3D.new()
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(4000.0, 4000.0)
	fl.mesh = pm
	var fm: StandardMaterial3D = StandardMaterial3D.new()
	fm.albedo_color = Color(0.36, 0.36, 0.37)
	fl.material_override = fm
	body.add_child(fl)
	world.add_child(body)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sm: PanoramaSkyMaterial = PanoramaSkyMaterial.new()
	sm.panorama = load("res://car/test/sky_1k.hdr")
	env.sky.sky_material = sm
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -120.0, 0.0)
	sun.light_energy = 2.2
	sun.shadow_enabled = true
	world.add_child(sun)
	v = (load("res://vehicle/vehicle.tscn") as PackedScene).instantiate()
	world.add_child(v)
	car = (load("res://car/car_visual.tscn") as PackedScene).instantiate()
	v.add_child(car)
	cam = Camera3D.new()
	cam.fov = 34.0
	v.add_child(cam)
	cam.make_current()
	v.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.1, 0.0)))
	await _wait(1.5)
	await _shot("rest", Vector3(-7.0, 0.8, -0.3), Vector3(0.0, 0.5, -0.1))
	await _shot("rest34", Vector3(-3.5, 1.0, -4.6), Vector3(0.0, 0.5, -0.1))
	var s0: float = v.wheels[2].spin
	v.throttle = 1.0
	await _wait(1.2)
	print("spin while accelerating (must grow): ", snappedf(v.wheels[2].spin - s0, 0.1), "  z travelled (must be negative): ", snappedf(v.global_position.z, 0.1))
	await _shot("launch", Vector3(-7.0, 0.8, -0.3), Vector3(0.0, 0.5, -0.1))
	await _wait(2.5)
	v.throttle = 0.4
	v.steer = 0.35
	await _wait(0.8)
	await _shot("corner_right", Vector3(-3.2, 1.0, -4.8), Vector3(0.0, 0.5, -0.1))
	v.steer = 0.0
	v.throttle = 0.0
	v.brake = 1.0
	await _wait(0.5)
	await _shot("brake", Vector3(3.6, 1.2, 4.6), Vector3(0.0, 0.5, 0.0))
	await _shot("cockpit", Vector3.INF, Vector3.ZERO)
	quit()


func _wait(t: float) -> void:
	await create_timer(t).timeout


func _shot(n: String, at: Vector3, to: Vector3) -> void:
	if at == Vector3.INF:
		cam.transform = car.cockpit_eye.transform
		cam.fov = 60.0
	else:
		cam.transform = Transform3D(Basis.IDENTITY, at).looking_at(to)
	for i: int in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/v_%s.png" % [out, n])
	print("%s  %.1f km/h gear %d rpm %d steer %.2f" % [n, v.speed * 3.6, v.gear, v.rpm, v.steer_angle])
	for i: int in 4:
		var w: WheelState = v.wheels[i]
		var hub: Vector3 = v.global_transform * w.hub_local
		var rest: float = float(car.dims.radius_front)
		print("   %s hub height above ground %.3f (tyre %.3f)  travel vs showroom %+.3f  wheel spin %.1f rad/s  grounded %s" % [["FL", "FR", "RL", "RR"][i], hub.y, rest, w.hub_local.y - rest, w.omega, w.grounded])
