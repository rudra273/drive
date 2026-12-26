extends SceneTree
## Bus visual, headless: files, public interface, wheels on the ground line, and a ride on the real physics body.
## HEAVY_MAX=170 tools/heavy.sh godot --headless --fixed-fps 60 -s res://tests/bus_visual_test.gd      Exit code 1 on failure.

const Registry := preload("res://vehicle/registry.gd")
const MAX_TRIS: Array[int] = [10000, 24000, 47000]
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
	print("RESULT: ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _tris(m: Mesh) -> int:
	var n := 0
	for s: int in m.get_surface_count():
		n += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n


func _files() -> void:
	var dims: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BusVisual.DIMS_PATH))
	var car: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://car/car_dims.json"))
	var missing: Array = car.keys().filter(func(k: String) -> bool: return not dims.has(k))
	_ok("bus_dims.json has every key of car_dims.json", missing.is_empty(), str(missing))
	for t: int in 3:
		var root: Node = (load(BusVisual.MODELS[t]) as PackedScene).instantiate()
		var tris := 0
		var box := AABB()
		var shell := Vector2.ZERO ## front and rear end of the painted body; the mirrors reach 14 cm further forward
		for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			var wheel := String(mi.name).begins_with("Wheel")
			tris += _tris(mi.mesh) * (2 if wheel else 1)
			if wheel:
				var a: AABB = mi.mesh.get_aabb()
				var r: float = dims["radius_front" if mi.name == &"WheelF" else "radius_rear"]
				_ok("level %d %s lowest point is one radius below the hub" % [t, mi.name], absf(-a.position.y - r) < (0.016 if t == 0 else 0.006), # Low is a coarse polygon: a flat of 15 mm
					 "%.4f m for %.4f m" % [-a.position.y, r])
			elif mi.name == &"Body":
				box = mi.mesh.get_aabb()
				shell = Vector2(1e9, -1e9)
				for p: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]: shell = Vector2(minf(shell.x, p.z), maxf(shell.y, p.z))
		_ok("level %d triangles" % t, tris <= MAX_TRIS[t], str(tris))
		_ok("level %d body size against bus_dims.json" % t, absf(shell.x - float(dims.front_overhang_z)) < 0.03 and absf(shell.y - float(dims.rear_z)) < 0.03 and absf(box.end.y - float(dims.height)) < 0.08 and absf(box.size.x - float(dims.width_mirrors)) < 0.12, "%s, shell z %s" % [box.size, shell])
		root.free()


func _interface() -> void:
	var bus: Node3D = (load("res://bus/bus_visual.tscn") as PackedScene).instantiate()
	var car: Node3D = (load("res://car/car_visual.tscn") as PackedScene).instantiate()
	var lost: Array[String] = []
	for m: Dictionary in (car.get_script() as Script).get_script_method_list():
		var n: String = m.name
		if n.begins_with("_") or n.begins_with("@"): continue
		var same := (bus.get_script() as Script).get_script_method_list().filter(func(x: Dictionary) -> bool: return x.name == n)
		if same.is_empty() or (same[0].args as Array).size() != (m.args as Array).size(): lost.append(n + "()")
	for p: Dictionary in (car.get_script() as Script).get_script_property_list():
		var n: String = p.name
		if not n.begins_with("_") and not n.ends_with(".gd") and not n in bus: lost.append(n)
	_ok("every public method and property of CarVisual exists", lost.is_empty(), str(lost))
	car.free()
	root.add_child(bus) # no Vehicle anywhere: must simply work
	await process_frame
	_ok("five liveries or more", bus.paint_names().size() >= 5, str(bus.paint_names()))
	for i: int in bus.paint_names().size(): bus.set_paint(i)
	for i: int in bus.destination_names().size(): bus.set_destination(i)
	for t: int in 3:
		bus.set_quality(t)
		_ok("level %d dressed" % t, bus.tier == t and bus._body.mesh != null and bus._axles[1].multimesh.mesh != null)
	for on: bool in [true, false]:
		bus.set_cockpit_view(on); bus.set_night(on); bus.set_headlights(on)
	bus.set_dirt(0.5); bus.pose_showroom(0.4, 1.0, 1.0); bus.set_wheel_blur(0.5)
	_ok("markers", bus.cockpit_eye is Marker3D and bus.hood_eye is Marker3D)
	bus.free()


func _ride() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000, 10, 4000)
	cs.shape = box
	ground.add_child(cs)
	ground.position.y = -5.0
	root.add_child(ground)
	var v := Registry.make(Registry.find("bus")) as Vehicle
	root.add_child(v)
	var bus := (load("res://bus/bus_visual.tscn") as PackedScene).instantiate() as BusVisual
	v.add_child(bus)
	v.reset_to(Transform3D.IDENTITY)
	for i: int in 120:
		await physics_frame
		bus.update_from(v, 1.0 / 60.0)
	var worst := 0.0
	for i: int in 4: worst = maxf(worst, absf((v.global_transform * bus._hubs[i]).y - bus._radius))
	_ok("standing: tyres touch the ground line", worst < 0.02, "worst gap %.4f m" % worst)
	for i: int in 4:
		var h: Vector3 = bus._hubs[i]
		worst = maxf(worst, absf(absf(h.z) - 2.8) + absf(absf(h.x) - (1.04 if i < 2 else 0.885)))
	_ok("hubs sit where bus_dims.json puts them", worst < 0.03, "%.4f m" % worst)
	v.throttle = 1.0
	for i: int in 300:
		await physics_frame
		bus.update_from(v, 1.0 / 60.0)
	v.throttle = 0.2; v.steer = 1.0
	var blinked := false
	for i: int in 120:
		await physics_frame
		bus.update_from(v, 1.0 / 60.0)
		blinked = blinked or bus._blink_shown.y > 0.5
	_ok("moving and steering right: hand wheel follows", v.speed > 2.0 and v.steer_angle > 0.05 and not bus._steering.basis.is_equal_approx(Basis.IDENTITY), "%.1f m/s, %.2f rad" % [v.speed, v.steer_angle])
	_ok("right indicator flashes in a tight slow turn", blinked)
	v.brake = 1.0; v.throttle = 0.0
	for i: int in 20:
		await physics_frame
		bus.update_from(v, 1.0 / 60.0)
	_ok("brake lamps", bus._brake_shown > 0.9)
	bus.set_cockpit_view(true)
	bus.auto_cockpit = false
	bus.update_from(v, 1.0 / 60.0)
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	var mem := OS.get_static_memory_usage()
	for i: int in 2000: bus.update_from(v, 1.0 / 60.0)
	_ok("2000 updates leave no objects behind", Performance.get_monitor(Performance.OBJECT_COUNT) == objects, "memory change %d bytes" % (OS.get_static_memory_usage() - mem))
	v.queue_free()
	await process_frame
