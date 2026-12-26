extends RefCounted
## What the game knows about worlds that are not loaded: the names of their places and the roads that lead out of them.
## It comes from world_links.json, a small copy of what is in the worlds' own data. Renew it after building a world:
##   HEAVY_MAX=60 tools/heavy.sh godot --headless -s res://tests/journey_test.gd -- parts=links write=1
## tests/journey_test.gd parts=map fails when it is out of date. Until then nothing breaks: every world that opens tells what is really there.

const FILE := "res://game/world_links.json"
const Worlds := preload("res://game/worlds.gd")

static var _all := {}
static var _read := false

static func _known(id: String) -> Dictionary:
	if not _read:
		_read = true
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
		if j is Dictionary:
			for k: String in j:
				if not _all.has(k):
					_all[k] = j[k]
	return _all.get(id, {})

static func places(id: String) -> Array:
	return _known(id).get("places", [])

static func has_place(id: String, place: String) -> bool:
	return place in places(id)

## Each {id, to, to_exit}, in the world's own order.
static func exits(id: String) -> Array:
	return _known(id).get("exits", [])

## From the world that has just opened.
static func learn(id: String, world: Node3D) -> void:
	_known(id)
	var out := {"places": [], "exits": []}
	if world.has_method("places"):
		for p: Dictionary in world.places():
			out.places.append(str(p.name))
	if world.has_method("exits"):
		for e: Dictionary in world.exits():
			out.exits.append({"id": str(e.id), "to": str(e.to), "to_exit": str(e.to_exit)})
	_all[id] = out

## The same, read from the world's data file without building it. {} for a world that is a scene of its own.
static func scan(entry: Dictionary) -> Dictionary:
	if str(entry.data).is_empty():
		return {}
	var d: Dictionary = load(entry.data).get("d")
	var out := {"places": [], "exits": []}
	for p: Dictionary in d.get("places", []):
		out.places.append(str(p.name))
	for l: Dictionary in d.get("links", []):
		out.exits.append({"id": str(l.id), "to": str(l.to), "to_exit": str(l.to_exit)})
	return out

## Every road between two of these worlds once, as {a, b, open: true}, and those that lead to a world which is not here or has
## no road back as {a, b, open: false}.
static func roads(ids: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in ids:
		for e: Dictionary in exits(id):
			var is_open := _opens(ids, e)
			var twice := is_open and out.any(func(r: Dictionary) -> bool: return r.open and r.a == e.to and r.b == id)
			if not twice:
				out.append({"a": id, "b": str(e.to), "open": is_open})
	return out

static func _opens(ids: Array, e: Dictionary) -> bool:
	return e.to in ids and exits(e.to).any(func(o: Dictionary) -> bool: return o.id == e.to_exit)

static func ids() -> Array:
	return Worlds.list().map(func(w: Dictionary) -> String: return w.id)

## The worlds driven through from one to the other, both included. Just [from] when they are the same, empty when no road leads there.
static func way(from: String, to: String, among: Array = ids()) -> PackedStringArray:
	var before := {from: ""}
	var todo: Array[String] = [from]
	while not todo.is_empty() and not before.has(to):
		var at: String = todo.pop_front()
		for e: Dictionary in exits(at):
			if not before.has(e.to) and _opens(among, e):
				before[str(e.to)] = at
				todo.append(str(e.to))
	var out := PackedStringArray()
	if before.has(to) and to in among:
		var at := to
		while not at.is_empty():
			out.insert(0, at)
			at = before[at]
	return out

## Id of the exit of `from` that leads towards `to`, or "".
static func exit_towards(from: String, to: String) -> String:
	var all := ids()
	var w := way(from, to, all)
	if w.size() < 2:
		return ""
	for e: Dictionary in exits(from):
		if e.to == w[1] and _opens(all, e):
			return str(e.id)
	return ""
