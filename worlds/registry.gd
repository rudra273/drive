class_name WorldRegistry
extends RefCounted
## Every selectable world, in menu order.
## `scene` worlds are instantiated, `data` worlds run on the shared OpenWorld engine. default_time indexes time_names(). `dust`: ground look for tyre spray, see game/effects.gd.
const LIST: Array[Dictionary] = [
	{"id": "coast", "name": "Coast Circuit", "blurb": "Seven kilometres of cliffs, tunnel and viaduct. The closed racing loop.", "scene": "res://world/world.tscn", "data": "", "open": false, "default_time": 0},
	{"id": "desert", "name": "Desert Canyon", "blurb": "Red rock walls, long straights, dirt tracks and a dry lake bed.", "scene": "", "data": "res://worlds/desert/world.res", "open": true, "default_time": 1, "dust": "red"},
	{"id": "city", "name": "Night City", "blurb": "Street grid, avenues and a ring highway under the lights.", "scene": "", "data": "res://worlds/city/world.res", "open": true, "default_time": 4},
	{"id": "snow", "name": "Snow Mountains", "blurb": "Switchbacks, a frozen lake and quiet village roads.", "scene": "", "data": "res://worlds/snow/world.res", "open": true, "default_time": 3, "dust": "snow"},
	{"id": "island", "name": "Tropical Island", "blurb": "Palms, beaches and the road up the volcano.", "scene": "", "data": "res://worlds/island/world.res", "open": true, "default_time": 0},
	{"id": "country", "name": "Green Countryside", "blurb": "Rolling fields, stone walls and farm lanes.", "scene": "", "data": "res://worlds/country/world.res", "open": true, "default_time": 1},
	{"id": "hills", "name": "Hill Town", "blurb": "Ghat roads with hairpins, tea gardens and a busy bazaar on the ridge.", "scene": "", "data": "res://worlds/hills/world.res", "open": true, "default_time": 1},
	{"id": "forest", "name": "Forest Trails", "blurb": "Tall spruce, river fords and an old timber bridge. Half the roads are trails.", "scene": "", "data": "res://worlds/forest/world.res", "open": true, "default_time": 1},
	{"id": "circuit", "name": "Grand Prix Circuit", "blurb": "Five and a half kilometres of kerbs, esses, grandstands and a coastal viaduct.", "scene": "", "data": "res://worlds/circuit/world.res", "open": true, "default_time": 0},
]

static func find(id: String) -> Dictionary:
	for w in LIST: if w.id == id: return w
	return {}

## Worlds whose data is really in this build.
static func available() -> Array[Dictionary]:
	var o: Array[Dictionary] = []
	for w in LIST: if ResourceLoader.exists(w.scene if w.scene != "" else w.data): o.append(w)
	return o

## New, unbuilt world node. Add it to the tree, then `await node.build()`.
static func create(id: String) -> Node3D:
	var w := find(id)
	if w.is_empty(): return null
	if w.scene != "": return (load(w.scene) as PackedScene).instantiate()
	var o := OpenWorld.new()
	o.world_id = id
	return o
