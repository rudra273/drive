extends RefCounted
## The journeys of the game: long drives through several worlds with goals on the way. Data only; game/journey.gd drives one.
##
## To add one, append an entry:
## id, name, blurb
## vehicles   ids of vehicle/registry.gd that may drive it. The player's own is kept if it is one of them, else the first is taken
## kind       "bus": stop at each goal, doors open, people get on and off, a gentle drive earns comfort points
##            "view": stop at each goal and look around for a moment. "pass": just get there
## start      [world, place] where a new journey begins
## goals      [world, place] in driving order. A place may be used again later on
## skip_missing (optional) leave out goals that do not exist or cannot be reached by road, instead of hiding the whole journey
## Worlds are ids of worlds/registry.gd, places the names on their maps (game/world_links.json lists them all). The game finds the way
## itself. A journey with a world, place, road or vehicle that is not in this build is not offered.

const Atlas := preload("res://game/atlas.gd")
const Vehicles := preload("res://vehicle/registry.gd")

const LIST: Array[Dictionary] = [
	{"id": "hill_line", "name": "The Hill Line", "blurb": "A day at the wheel of the country bus, from the farms up to the snow. Brake gently: people are standing.",
		"vehicles": ["bus"], "kind": "bus", "start": ["country", "Lakeside"],
		"goals": [["country", "Village Square"], ["country", "Stone Bridge"], ["country", "Oak Wood"], ["hills", "Tea Factory"], ["hills", "Bus Stand"], ["hills", "Hill Town"], ["snow", "Village Square"]]},
	{"id": "viewpoints", "name": "Seven Views", "blurb": "Two wheels and nothing to deliver. Stop at every viewpoint and take it in.",
		"vehicles": ["bike"], "kind": "view", "start": ["country", "Village Square"],
		"goals": [["country", "Beacon Hill"], ["hills", "Misty Falls"], ["hills", "Ridge View"], ["snow", "Summit Viewpoint"], ["snow", "Frozen Lake"], ["forest", "Gorge View"], ["forest", "Lake Jetty"]]},
	{"id": "long_way", "name": "The Long Way", "blurb": "From the desert to the sea through every world that has a road. Take your time, or do not.",
		"vehicles": ["buggy", "car"], "kind": "pass", "start": ["desert", "Long Straight"], "skip_missing": true,
		"goals": [["desert", "Red Arch"], ["country", "Stone Bridge"], ["hills", "Hill Town"], ["snow", "Eagle Pass"], ["forest", "River Ford"], ["city", "Grand Circle"], ["island", "Crater Rim"]]},
	{"id": "race_day", "name": "Race Day", "blurb": "Out of the city lights and through the headland tunnel to the Grand Prix grid. Put a flying lap together.",
		"vehicles": ["formula", "car"], "kind": "pass", "start": ["city", "Grand Circle"],
		"goals": [["circuit", "Ravine Viaduct"], ["circuit", "Starting Grid"], ["circuit", "High-Speed Esses"], ["circuit", "Ocean Straight"], ["circuit", "Pit Lane"]]},
]

## Entries added by tests.
static var extra: Array[Dictionary] = []

## Those that can be driven in this build. goals come out as {world, place, key}.
static func list() -> Array[Dictionary]:
	var worlds := Atlas.ids()
	var vehicles: Array = Vehicles.list().map(func(v: Dictionary) -> String: return v.id)
	var out: Array[Dictionary] = []
	for j: Dictionary in LIST + extra:
		var r := _resolve(j, worlds, vehicles)
		if not r.is_empty():
			out.append(r)
	return out

static func find(id: String) -> Dictionary:
	for j in list():
		if j.id == id:
			return j
	return {}

static func _resolve(j: Dictionary, worlds: Array, vehicles: Array) -> Dictionary:
	var ride: Array = (j.get("vehicles", []) as Array).filter(func(v: String) -> bool: return v in vehicles)
	var start: Array = j.get("start", [])
	if ride.is_empty() or start.size() != 2 or not start[0] in worlds or not Atlas.has_place(start[0], start[1]):
		return {}
	var goals: Array[Dictionary] = []
	var used := {}
	var at: String = start[0]
	for g: Array in j.get("goals", []):
		if not g[0] in worlds or not Atlas.has_place(g[0], g[1]) or Atlas.way(at, g[0], worlds).is_empty():
			if j.get("skip_missing", false):
				continue
			return {}
		at = g[0]
		var key := "%s/%s" % [g[0], g[1]]
		used[key] = int(used.get(key, 0)) + 1
		goals.append({"world": str(g[0]), "place": str(g[1]), "key": key if used[key] == 1 else "%s#%d" % [key, used[key]]})
	if goals.size() < 2:
		return {}
	var through: Array[String] = [start[0]]
	for g in goals:
		for w: String in Atlas.way(through[-1], g.world, worlds):
			if w != through[-1]:
				through.append(w)
	return {"id": str(j.id), "name": str(j.get("name", j.id)), "blurb": str(j.get("blurb", "")), "vehicles": ride, "kind": str(j.get("kind", "pass")),
		"start": {"world": str(start[0]), "place": str(start[1])}, "goals": goals, "through": through}
