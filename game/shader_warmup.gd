extends Node3D
## Draws one small stand-in for each shader behind the loading screen, with and without headlights, so that nothing is compiled while
## driving, such as when the lights first go on in a tunnel. This is for the world that is loaded. The other worlds get theirs in the
## menu (shader_prep.gd), from the names in shader_list.json. tests/crossing_test.gd checks it; parts=shaders write=1 renews it.

const LIST := "res://game/shader_list.json"
const PER_FRAME := 3
## Traffic and people, which are in no world but may turn up in any.
const ALWAYS: PackedStringArray = ["res://game/traffic/traffic.gdshader|m", "res://game/traffic/person.gdshader|m", "res://car/shaders/contact.gdshader|mn"]

## The engine forgets a compiled shader together with the last material that uses it, so they are held here. Freed worlds need no
## compiling again either.
static var _held := {}
static var _done := {} ## "tier key" of all that has been drawn
static var running := 0

static func is_done(tier: int, key: String) -> bool:
	return _done.has("%d %s" % [tier, key]) or (key.ends_with("n") and _done.has("%d %s" % [tier, key.trim_suffix("n")]))

static func mark_done(tier: int, key: String) -> void:
	_done["%d %s" % [tier, key]] = true

## What this node needs of a world: "shader path|m or s" (m: drawn as MultiMesh), and an n behind that when nothing drawn with it casts a
## shadow: that takes one more program, which most of a world never needs.
static func shaders_of(world: Node) -> PackedStringArray:
	var out := {}
	var todo: Array[Node] = [world]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children())
		var g := n as GeometryInstance3D
		if g == null:
			continue
		var many := n as MultiMeshInstance3D
		var one := n as MeshInstance3D
		var mesh: Mesh = many.multimesh.mesh if many and many.multimesh else one.mesh if one else null
		for m in _materials(g, mesh):
			if m is ShaderMaterial and (m as ShaderMaterial).shader and not (m as ShaderMaterial).shader.resource_path.is_empty():
				var k: String = (m as ShaderMaterial).shader.resource_path + ("|m" if many else "|s")
				out[k] = out.get(k, false) or g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var keys := PackedStringArray()
	for k: String in out:
		keys.append(k if out[k] else k + "n")
	keys.sort()
	return keys

static func _materials(g: GeometryInstance3D, mesh: Mesh) -> Array[Material]:
	if g.material_override or mesh == null:
		return [g.material_override]
	var out: Array[Material] = []
	for s in mesh.get_surface_count():
		var own: Material = (g as MeshInstance3D).get_surface_override_material(s) if g is MeshInstance3D else null
		out.append(own if own else mesh.surface_get_material(s))
	return out

## All materials in use below this node. Whoever holds them keeps their textures and shaders loaded.
static func materials_of(root: Node) -> Array[Material]:
	var out: Array[Material] = []
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = (n as MeshInstance3D).mesh if n is MeshInstance3D else (n as MultiMeshInstance3D).multimesh.mesh if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh else null
		for m in _materials(n, mesh):
			if m and not m in out:
				out.append(m)
	return out

static func listed(world_id: String, tier: int) -> PackedStringArray:
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST)) if FileAccess.file_exists(LIST) else null
	return PackedStringArray(((j as Dictionary).get(world_id, {}) as Dictionary).get(str(tier), [])) if j is Dictionary else PackedStringArray()

## Below the running world, while the loading screen is up or the graphics level changes. Only what has not been drawn before takes time.
func run(world: Node3D, camera: Camera3D, tier: int) -> void:
	if DisplayServer.get_name() == "headless":
		queue_free()
		return
	var todo := {}
	for k in shaders_of(world) + ALWAYS:
		if not is_done(tier, k):
			todo[k] = true
	running += 1
	var lamp := SpotLight3D.new()
	lamp.spot_range = 60.0
	lamp.spot_angle = 60.0
	lamp.light_energy = 0.001 # counts as a light, but nobody sees it
	add_child(lamp)
	global_transform = camera.global_transform
	var keys: Array = todo.keys()
	for lit: bool in [false, true]:
		lamp.visible = lit
		var i := 0
		while i < keys.size():
			var shown: Array[Node] = []
			for k: String in keys.slice(i, i + PER_FRAME):
				var n := stand_in(k)
				if n:
					n.position = Vector3(0.3 * shown.size() - 0.3, 0.0, 3.0) # behind the camera: drawn all the same, see the box below, and never seen
					add_child(n)
					shown.append(n)
			i += PER_FRAME
			# Drawn at the end of this frame. Never wait for the drawing itself: a hidden window does not draw, and loading would hang.
			await get_tree().process_frame
			await get_tree().process_frame
			for n in shown:
				n.free()
	for k: String in todo:
		mark_done(tier, k)
	running -= 1
	queue_free()

static func stand_in(key: String) -> GeometryInstance3D:
	var path := key.get_slice("|", 0)
	var shader := load(path) as Shader if ResourceLoader.exists(path) else null
	if shader == null:
		return null
	_held[path] = shader
	var m := ShaderMaterial.new()
	m.shader = shader
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.2
	var out: GeometryInstance3D
	if "|m" in key:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = box
		mm.instance_count = 1
		out = MultiMeshInstance3D.new()
		(out as MultiMeshInstance3D).multimesh = mm
	else:
		out = MeshInstance3D.new()
		(out as MeshInstance3D).mesh = box
	out.material_override = m
	if key.ends_with("n"):
		out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0) # some move their vertices far away
	return out
