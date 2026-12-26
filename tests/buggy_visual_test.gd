extends SceneTree
## Buggy visual, headless: files, public interface, wheels on the ground line, and a ride on the real physics body.
## HEAVY_MAX=170 tools/heavy.sh godot --headless --fixed-fps 60 -s res://tests/buggy_visual_test.gd      Exit code 1 on failure.

const MAX_TRIS: Array[int] = [9000, 23000, 45000]
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(what: String, good: bool, note: String = "") -> void:
	fails += 0 if good else 1
	print("  %s %s  %s" % ["ok  " if good else "FAIL", what, note])


func _run() -> void:
	_files()
	await _interface()
	await _ride()
	await _rivals()
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _tris(m: Mesh) -> int:
	var n := 0
	for s: int in m.get_surface_count():
		n += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n


func _files() -> void:
	var dims: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BuggyVisual.DIMS_PATH))
	var car: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://car/car_dims.json"))
	var missing: Array = car.keys().filter(func(k: String) -> bool: return not dims.has(k))
	_ok("buggy_dims.json has every key of car_dims.json", missing.is_empty(), str(missing))
	for t: int in 3:
		var root: Node = (load(BuggyVisual.MODELS[t]) as PackedScene).instantiate()
		var tris := 0
		var box := AABB()
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var wheel := String(mi.name).begins_with("Wheel")
			tris += _tris(mi.mesh) * (4 if wheel or mi.name == &"Arm" else 1)
			if wheel:
				var a: AABB = mi.mesh.get_aabb()
				var r: float = dims["radius_front"]
				_ok("level %d %s lowest point is one radius below the hub" % [t, mi.name], absf(-a.position.y - r) < (0.016 if t == 0 else 0.006), # Low is a coarse polygon: a flat of 15 mm
					 "%.4f m for %.4f m" % [-a.position.y, r])
			elif mi.name == &"Body":
				box = mi.mesh.get_aabb()
		_ok("level %d triangles" % t, tris <= MAX_TRIS[t], str(tris))
		_ok("level %d body size against buggy_dims.json" % t, absf(box.position.z - float(dims.front_overhang_z)) < 0.05 and absf(box.end.z - float(dims.rear_z)) < 0.05 and absf(box.end.y - float(dims.height)) < 0.05 and box.size.x <= float(dims.width) + 0.03, "%s, z %.3f .. %.3f, top %.3f" % [box.size, box.position.z, box.end.z, box.end.y])
		root.free()
	var kb := 0.0
	for f: String in DirAccess.get_files_at("res://buggy"):
		if not f.ends_with(".import"): continue
		var c := ConfigFile.new()
		c.load("res://buggy/" + f)
		for d: String in c.get_value("deps", "dest_files", []): kb += FileAccess.get_file_as_bytes(d).size() / 1024.0
	_ok("imported files at most 5 MB", kb > 100.0 and kb < 5120.0, "%.0f KB" % kb)


func _interface() -> void:
	var buggy: Node3D = (load("res://buggy/buggy_visual.tscn") as PackedScene).instantiate()
	var car: Node3D = (load("res://car/car_visual.tscn") as PackedScene).instantiate()
	var lost: Array[String] = []
	for m: Dictionary in (car.get_script() as Script).get_script_method_list():
		var n: String = m.name
		if n.begins_with("_") or n.begins_with("@"): continue
		var same := (buggy.get_script() as Script).get_script_method_list().filter(func(x: Dictionary) -> bool: return x.name == n)
		if same.is_empty() or (same[0].args as Array).size() != (m.args as Array).size(): lost.append(n + "()")
	for p: Dictionary in (car.get_script() as Script).get_script_property_list():
		var n: String = p.name
		if not n.begins_with("_") and not n.ends_with(".gd") and not n in buggy: lost.append(n)
	_ok("every public method and property of CarVisual exists", lost.is_empty(), str(lost))
	car.free()
	root.add_child(buggy) # no Vehicle anywhere: must simply work
	await process_frame
	_ok("five liveries or more", buggy.paint_names().size() >= 5, str(buggy.paint_names()))
	for i: int in buggy.paint_names().size(): buggy.set_paint(i)
	for t: int in 3:
		buggy.set_quality(t)
		_ok("level %d dressed" % t, buggy.tier == t and buggy._body.mesh != null and buggy._wheels.multimesh.mesh != null and buggy._arms.multimesh.mesh != null)
	for on: bool in [true, false]:
		buggy.set_cockpit_view(on); buggy.set_night(on); buggy.set_headlights(on)
	buggy.set_dirt(0.5); buggy.pose_showroom(0.4, 1.0, 1.0); buggy.set_wheel_blur(0.5)
	_ok("markers", buggy.cockpit_eye is Marker3D and buggy.hood_eye is Marker3D)
	buggy.free()


func _ride() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000, 10, 4000)
	cs.shape = box
	ground.add_child(cs)
	ground.position.y = -5.0
	root.add_child(ground)
	var v := (load("res://vehicle/vehicle.tscn") as PackedScene).instantiate() as Vehicle
	v.spec = BuggySpec.new()
	v.dims_path = BuggyVisual.DIMS_PATH
	root.add_child(v)
	var buggy := (load("res://buggy/buggy_visual.tscn") as PackedScene).instantiate() as BuggyVisual
	v.add_child(buggy)
	v.reset_to(Transform3D.IDENTITY)
	for i: int in 120:
		await physics_frame
		buggy.update_from(v, 1.0 / 60.0)
	var worst := 0.0
	for i: int in 4: worst = maxf(worst, absf((v.global_transform * buggy._hubs[i]).y - buggy._radius))
	_ok("standing: tyres touch the ground line", worst < 0.02, "worst gap %.4f m" % worst)
	for i: int in 4:
		var h: Vector3 = buggy._hubs[i]
		worst = maxf(worst, absf(absf(h.z) - 1.4) + absf(absf(h.x) - (0.92 if i < 2 else 0.96)))
	_ok("hubs sit where buggy_dims.json puts them", worst < 0.03, "%.4f m" % worst)
	v.throttle = 1.0
	for i: int in 300:
		await physics_frame
		buggy.update_from(v, 1.0 / 60.0)
	_ok("flag streams at speed", buggy._wind > 0.5 or buggy._wind_to > 0.5, "%.2f at %.0f km/h" % [buggy._wind, v.speed * 3.6])
	v.throttle = 0.2; v.steer = 1.0
	for i: int in 120:
		await physics_frame
		buggy.update_from(v, 1.0 / 60.0)
	_ok("moving and steering right: hand wheel follows", v.speed > 2.0 and v.steer_angle > 0.05 and not buggy._steering.basis.is_equal_approx(Basis.IDENTITY), "%.1f m/s, %.2f rad" % [v.speed, v.steer_angle])
	v.brake = 1.0; v.throttle = 0.0
	for i: int in 20:
		await physics_frame
		buggy.update_from(v, 1.0 / 60.0)
	_ok("brake lamps", buggy._brake_shown > 0.9)
	buggy.set_cockpit_view(true)
	buggy.auto_cockpit = false
	buggy.update_from(v, 1.0 / 60.0)
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	var mem := OS.get_static_memory_usage()
	for i: int in 2000: buggy.update_from(v, 1.0 / 60.0)
	_ok("2000 updates leave no objects behind", Performance.get_monitor(Performance.OBJECT_COUNT) == objects, "memory change %d bytes" % (OS.get_static_memory_usage() - mem))
	v.queue_free()
	await process_frame


func _rivals() -> void:
	var list: Array[BuggyRival] = []
	for i: int in 5:
		var r := (load("res://buggy/buggy_rival.tscn") as PackedScene).instantiate() as BuggyRival
		root.add_child(r)
		r.set_look(i)
		list.append(r)
	await process_frame
	var m := list[0]._body.mesh
	_ok("rival triangles", _tris(m) <= 5200, str(_tris(m)))
	var draws := 0
	for mi: MeshInstance3D in list[0].find_children("*", "MeshInstance3D", true, false):
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: draws += mi.mesh.get_surface_count()
	_ok("rival draws", draws <= 3, str(draws))
	_ok("rivals share one mesh and own their colours", list[4]._body.mesh == m and list[4]._mat != list[0]._mat)
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	for i: int in 500:
		for r: BuggyRival in list: r.pose(1.0 / 60.0, 30.0, 0.1, i * 0.4)
	_ok("2500 rival updates leave no objects behind", Performance.get_monitor(Performance.OBJECT_COUNT) == objects)
	for r: BuggyRival in list: r.free()
