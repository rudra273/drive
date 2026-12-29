extends SceneTree
## Formula GP visual, headless: files, CarVisual public interface parity, wheels on ground line, physics ride, and single-draw rivals.
## HEAVY_MAX=170 tools/heavy.sh godot --headless --fixed-fps 60 -s res://tests/formula_visual_test.gd      Exit code 1 on failure.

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
	var dims: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FormulaVisual.DIMS_PATH))
	var car: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://car/car_dims.json"))
	var missing: Array = car.keys().filter(func(k: String) -> bool: return not dims.has(k))
	_ok("formula_dims.json has every key of car_dims.json", missing.is_empty(), str(missing))
	for t: int in 3:
		var root_node: Node = (load(FormulaVisual.MODELS[t]) as PackedScene).instantiate()
		var tris := 0
		var box := AABB()
		for mi: MeshInstance3D in root_node.find_children("*", "MeshInstance3D", true, false):
			var wheel := String(mi.name).begins_with("Wheel")
			tris += _tris(mi.mesh) * (4 if wheel or mi.name == &"Arm" else 1)
			if wheel:
				var a: AABB = mi.mesh.get_aabb()
				var r: float = dims["radius_front"]
				_ok("level %d %s lowest point is one radius below the hub" % [t, mi.name], absf(-a.position.y - r) < (0.016 if t == 0 else 0.006),
					"%.4f m for %.4f m" % [-a.position.y, r])
			elif mi.name == &"Body":
				box = mi.mesh.get_aabb()
		_ok("level %d triangles" % t, tris <= MAX_TRIS[t], str(tris))
		_ok("level %d body size against formula_dims.json" % t,
			absf(box.position.z - float(dims.front_overhang_z)) < 0.08
			and absf(box.end.z - float(dims.rear_z)) < 0.08
			and absf(box.end.y - float(dims.height)) < 0.06
			and box.size.x <= float(dims.width) + 0.05,
			"%s, z %.3f .. %.3f, top %.3f" % [box.size, box.position.z, box.end.z, box.end.y])
		root_node.free()
	var kb := 0.0
	for f: String in DirAccess.get_files_at("res://formula"):
		if not f.ends_with(".import"): continue
		var c := ConfigFile.new()
		c.load("res://formula/" + f)
		for d: String in c.get_value("deps", "dest_files", []): kb += FileAccess.get_file_as_bytes(d).size() / 1024.0
	_ok("imported files at most 5 MB", kb > 50.0 and kb < 5120.0, "%.0f KB" % kb)


func _interface() -> void:
	var formula: Node3D = (load("res://formula/formula_visual.tscn") as PackedScene).instantiate()
	var car: Node3D = (load("res://car/car_visual.tscn") as PackedScene).instantiate()
	var lost: Array[String] = []
	for m: Dictionary in (car.get_script() as Script).get_script_method_list():
		var n: String = m.name
		if n.begins_with("_") or n.begins_with("@"): continue
		var same := (formula.get_script() as Script).get_script_method_list().filter(func(x: Dictionary) -> bool: return x.name == n)
		if same.is_empty() or (same[0].args as Array).size() != (m.args as Array).size(): lost.append(n + "()")
	for p: Dictionary in (car.get_script() as Script).get_script_property_list():
		var n: String = p.name
		if not n.begins_with("_") and not n.ends_with(".gd") and not n in formula: lost.append(n)
	_ok("every public method and property of CarVisual exists", lost.is_empty(), str(lost))
	car.free()
	root.add_child(formula)
	await process_frame
	_ok("eight team liveries", formula.paint_names().size() >= 8, str(formula.paint_names()))
	for i: int in formula.paint_names().size(): formula.set_paint(i)
	for t: int in 3:
		formula.set_quality(t)
		_ok("level %d dressed" % t, formula.tier == t and formula._body.mesh != null and formula._wheels.multimesh.mesh != null and formula._arms.multimesh.mesh != null)
	for on: bool in [true, false]:
		formula.set_cockpit_view(on); formula.set_night(on); formula.set_headlights(on)
	formula.set_dirt(0.5); formula.pose_showroom(0.3, 1.0, 1.0); formula.set_wheel_blur(0.5)
	_ok("markers", formula.cockpit_eye is Marker3D and formula.hood_eye is Marker3D)
	formula.free()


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
	v.spec = FormulaSpec.new()
	v.dims_path = FormulaVisual.DIMS_PATH
	root.add_child(v)
	var formula := (load("res://formula/formula_visual.tscn") as PackedScene).instantiate() as FormulaVisual
	v.add_child(formula)
	v.reset_to(Transform3D.IDENTITY)
	for i: int in 120:
		await physics_frame
		formula.update_from(v, 1.0 / 60.0)
	var worst := 0.0
	for i: int in 4: worst = maxf(worst, absf((v.global_transform * formula._hubs[i]).y - formula._radius))
	_ok("standing: slick tyres touch the ground line", worst < 0.02, "worst gap %.4f m" % worst)
	var half_wb := float(formula.dims["wheelbase"]) * 0.5
	var tf := float(formula.dims["track_front"]) * 0.5
	var tr := float(formula.dims["track_rear"]) * 0.5
	worst = 0.0
	for i: int in 4:
		var h: Vector3 = formula._hubs[i]
		worst = maxf(worst, absf(absf(h.z) - half_wb) + absf(absf(h.x) - (tf if i < 2 else tr)))
	_ok("hubs sit where formula_dims.json puts them", worst < 0.03, "%.4f m" % worst)
	v.throttle = 1.0
	for i: int in 240:
		await physics_frame
		formula.update_from(v, 1.0 / 60.0)
	v.throttle = 0.3; v.steer = 1.0
	for i: int in 90:
		await physics_frame
		formula.update_from(v, 1.0 / 60.0)
	_ok("moving and steering right: F1 wheel follows", v.speed > 5.0 and v.steer_angle > 0.03 and not formula._steering.basis.is_equal_approx(Basis.IDENTITY), "%.1f m/s, %.2f rad" % [v.speed, v.steer_angle])
	v.steer = 0.0; v.brake = 1.0; v.throttle = 0.0
	for i: int in 35:
		await physics_frame
		formula.update_from(v, 1.0 / 60.0)
	_ok("rear rain/brake LED and carbon disc heat", formula._brake_shown > 0.9 and formula._heat > 0.05, "brake %.2f, heat %.2f" % [formula._brake_shown, formula._heat])
	formula.set_cockpit_view(true)
	formula.auto_cockpit = false
	formula.update_from(v, 1.0 / 60.0)
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	var mem := OS.get_static_memory_usage()
	for i: int in 2000: formula.update_from(v, 1.0 / 60.0)
	_ok("2000 updates leave no objects behind", Performance.get_monitor(Performance.OBJECT_COUNT) == objects, "memory change %d bytes" % (OS.get_static_memory_usage() - mem))
	v.queue_free()
	ground.queue_free()
	await process_frame


func _rivals() -> void:
	var list: Array[FormulaRival] = []
	for i: int in 5:
		var r := (load("res://formula/formula_rival.tscn") as PackedScene).instantiate() as FormulaRival
		root.add_child(r)
		r.set_look(i)
		list.append(r)
	await process_frame
	var m := list[0]._body.mesh
	_ok("rival triangles", _tris(m) <= 5200, str(_tris(m)))
	var draws := 0
	for mi: MeshInstance3D in list[0].find_children("*", "MeshInstance3D", true, false):
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: draws += mi.mesh.get_surface_count()
	_ok("rival draws", draws <= 2, str(draws))
	_ok("rivals share one mesh and own their colours", list[4]._body.mesh == m and list[4]._mat != list[0]._mat)
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	for i: int in 500:
		for r: FormulaRival in list: r.pose(1.0 / 60.0, 65.0, 0.08, i * 0.4)
	_ok("2500 rival updates leave no objects behind", Performance.get_monitor(Performance.OBJECT_COUNT) == objects)
	for r: FormulaRival in list: r.free()
