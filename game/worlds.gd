extends RefCounted
## The list of worlds the player can pick, read from worlds/registry.gd. Without that file there is only the coast.
## Every entry comes out as {id, name, blurb, scene, data, default_time, preview, dust, race}. race is null for a world without one.
## A world is either a scene of its own or baked data for the shared OpenWorld engine, which the registry creates.

const REGISTRY := "res://worlds/registry.gd"
const COAST := {"id": "coast", "name": "Coast Circuit", "blurb": "A closed mountain road above the sea", "scene": "res://world/world.tscn", "default_time": 0}

## Worlds with a Race, and what is special about it: laps (else as many as fill about four minutes) and line, the start and finish in m along
## the main route (else the straightest place near the world's own start). A "race" field in the world's registry entry takes precedence.
## arch false: the world has its own start and finish (circuit: under the gantry, painted by the road shader).
const RACES := {"desert": {}, "coast": {}, "city": {}, "snow": {}, "island": {}, "country": {}, "hills": {}, "forest": {}, "circuit": {"line": 315.5, "arch": false}}

## Entries added by tests.
static var extra: Array[Dictionary] = []

static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in _raw() + extra:
		var n := _normal(e)
		if not n.is_empty() and (n.id == "coast" or ResourceLoader.exists(file(n))):
			out.append(n)
	if not out.any(func(e: Dictionary) -> bool: return e.id == "coast"):
		out.push_front(_normal(COAST))
	return out

## Empty when there is no such world in this install.
static func find(id: String) -> Dictionary:
	for e in list():
		if e.id == id:
			return e
	return {}

static func _raw() -> Array:
	if not ResourceLoader.exists(REGISTRY):
		return [COAST]
	var s := load(REGISTRY) as GDScript
	if s == null:
		return [COAST]
	var c := s.get_script_constant_map()
	return c["LIST"] if c.get("LIST") is Array else [COAST]

## The big file to read in the background before make().
static func file(e: Dictionary) -> String:
	return e.scene if not str(e.scene).is_empty() else e.data

## A new, unbuilt world, or null.
static func make(e: Dictionary) -> Node3D:
	if str(e.scene).is_empty():
		return (load(REGISTRY) as GDScript).call("create", e.id) as Node3D
	var s := load(e.scene)
	if s is PackedScene:
		return (s as PackedScene).instantiate() as Node3D
	return (s as GDScript).new() as Node3D if s is GDScript else null

static func _normal(e: Dictionary) -> Dictionary:
	var id := str(e.get("id", ""))
	if id.is_empty():
		return {}
	var preview := ""
	for p: String in [str(e.get("preview", "")), "res://worlds/%s/preview.png" % id, "res://worlds/%s/preview.jpg" % id, "res://worlds/%s/preview.webp" % id, "res://ui/previews/%s.jpg" % id]:
		if not p.is_empty() and ResourceLoader.exists(p):
			preview = p
			break
	return {"id": id, "name": str(e.get("name", id.capitalize())), "blurb": str(e.get("blurb", "")), "scene": str(e.get("scene", COAST.scene if id == "coast" else "")), "data": str(e.get("data", "")),
		"default_time": e.get("default_time", 0), "preview": preview, "dust": str(e.get("dust", "")), "race": e.get("race", RACES.get(id))}

## default_time may be an index or one of the world's own time names.
static func default_time(e: Dictionary, names: PackedStringArray) -> int:
	var d: Variant = e.get("default_time", 0)
	var i := names.find(d) if d is String else int(d)
	return clampi(i, 0, maxi(names.size() - 1, 0))
