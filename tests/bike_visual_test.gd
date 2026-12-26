extends SceneTree
## Headless check of the motorcycle's visual. Exit code 1 when something is wrong.
## HEAVY_MAX=120 tools/heavy.sh godot --headless --fixed-fps 60 --script res://tests/bike_visual_test.gd

const METHODS: PackedStringArray = ["paint_names", "paint_color", "set_paint", "set_dirt", "set_dirt_color", "set_quality", "set_night", "set_headlights",
	"set_cockpit_view", "update_from", "prewarm_flames", "pose_showroom", "set_wheel_blur", "refresh_ground_light", "set_ground_light"]
const LIMITS: Array[int] = [8000, 20000, 42000]

var fails: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	fails += 0 if ok else 1


func _run() -> void:
	var spec: BikeSpec = BikeSpec.new()
	var b: BikeVisual = (load("res://bike/bike_visual.tscn") as PackedScene).instantiate()
	root.add_child(b)
	await process_frame
	# --- interface: everything CarVisual offers
	var missing: PackedStringArray = PackedStringArray()
	for m: String in METHODS:
		if not b.has_method(m):
			missing.append(m)
	for v: String in ["cockpit_eye", "hood_eye", "auto_cockpit", "dims", "paint_index", "tier", "headlights", "cockpit_view", "dirt"]:
		if not v in b:
			missing.append(v)
	_check(missing.is_empty(), "public interface " + ", ".join(missing))
	_check(b.cockpit_eye is Marker3D and b.hood_eye is Marker3D and BikeVisual.EXHAUSTS.size() > 0, "eyes and exhaust points")
	_check(b.paint_names().size() >= 5, "%d paints" % b.paint_names().size())
	# --- measurements agree with the physics
	_check(is_equal_approx(b.dims.wheelbase, spec.wheelbase) and is_equal_approx(b.dims.radius_front, spec.radius_front) and is_equal_approx(b.dims.radius_rear, spec.radius_rear)
		and is_equal_approx(b.dims.tyre_round_front, spec.tyre_round_front) and is_equal_approx(b.dims.tyre_round_rear, spec.tyre_round_rear), "dims match bike_spec.gd")
	# --- models
	for t: int in 3:
		b.set_quality(t)
		var tris: int = 0
		var draws: int = 0
		for c: Node in b.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = c
			if mi.name in ["Screen", "Flares", "Flames"]:
				continue
			for s: int in mi.mesh.get_surface_count():
				draws += 0 if t == 0 and mi.name == "ShadowProxy" else 1      # Low has no real-time sun shadow
				if mi.name not in ["ContactShadow", "ShadowProxy"]:
					tris += (mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		_check(tris < LIMITS[t] and draws <= [8, 11, 11][t], "level %d: %d triangles, %d draws by day, with one shadow split" % [t, tris, draws])
		for steer: float in [0.0, -0.4, 0.4]:
			b.pose_showroom(steer, 1.1)
			_ground(b, "level %d, steered %.1f" % [t, steer])
	# --- on its suspension, from the physics state
	var bike: Bike = Bike.new()
	for at: Array in [[0.0, 0.0, 0.0], [0.06, 0.04, 0.0], [-0.05, 0.03, 0.2], [0.03, -0.06, -0.3]]:
		bike.wheels[0].hub_local = Vector3(0.0, spec.radius_front + at[0], -spec.wheelbase * 0.5)
		bike.wheels[1].hub_local = Vector3(0.0, spec.radius_rear + at[1], spec.wheelbase * 0.5)
		bike.wheels[0].steer = at[2]
		b.update_from(bike, 0.016)
		var f: float = (b.get_node("WheelF") as Node3D).position.y
		var r: float = (b.get_node("WheelR") as Node3D).position.y
		_check(absf(f - bike.wheels[0].hub_local.y) < 0.001 and absf(r - bike.wheels[1].hub_local.y) < 0.001, "axles follow the suspension %s" % [at])
	bike.free()
	# --- rider: hands stay on the grips and feet on the pegs in every pose
	var rig: Skeleton3D = b.get_node("Rig")
	var worst: float = 0.0
	for cockpit: bool in [false, true]:
		b.set_cockpit_view(cockpit)
		for p: Array in [[0, 0, 0, 0, 0], [1, 0, 0, 0, 0], [0, 1, 0, 0, 0], [0.2, 0, 1, 0.4, 0], [0.2, 0, -1, -0.4, 0], [0, 0.6, 0, 0, 1]]:
			b.pose_rider(p[0], p[1], p[2], p[3], p[4])
			for limb: Array in [["UarmR", "FarmR", "HandR"], ["UarmL", "FarmL", "HandL"], ["ThighR", "ShinR", "FootR"], ["ThighL", "ShinL", "FootL"]]:
				worst = maxf(worst, _stretch(rig, limb[0], limb[1]))
				if not cockpit: # in first person the legs are out of sight
					worst = maxf(worst, _stretch(rig, limb[1], limb[2]))
	_check(worst < 0.004, "limbs keep their length in every pose, worst %.1f mm" % (worst * 1000.0))
	b.free()
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


## How much a bone is pulled out of its length.
func _stretch(rig: Skeleton3D, from: String, to: String) -> float:
	var a: int = rig.find_bone(from)
	var c: int = rig.find_bone(to)
	return absf(rig.get_bone_pose_position(a).distance_to(rig.get_bone_pose_position(c)) - rig.get_bone_rest(a).origin.distance_to(rig.get_bone_rest(c).origin))


## Lowest vertex of both tyres against y = 0.
func _ground(b: BikeVisual, what: String) -> void:
	var low: PackedFloat32Array = PackedFloat32Array()
	for n: String in ["WheelF", "WheelR"]:
		var mi: MeshInstance3D = b.get_node(n)
		var y: float = 9.0
		for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			y = minf(y, (mi.transform * v).y)
		low.append(y)
	_check(absf(low[0]) < 0.008 and absf(low[1]) < 0.008, "tyres on the ground, %s: front %.1f mm, rear %.1f mm" % [what, low[0] * 1000.0, low[1] * 1000.0])
