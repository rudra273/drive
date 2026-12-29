class_name VehicleRegistry
extends RefCounted
## Every vehicle of the garage, in menu order. One entry is all the game needs to know about a vehicle.
##
## To add one: put its model and visual in a folder of its own, copy an entry below, and fill in what differs. Whatever is
## left out comes from DEFAULTS, which are the car's own numbers. A vehicle whose files are missing is not offered.
##
## scene    physics body with Vehicle's inputs and telemetry (any number of `wheels`)
## spec     script with the tuning, or "" for the one in the scene
## dims     measurements of the model as JSON, for bodies that have `dims_path`
## visual   scene with CarVisual's public interface (see docs/ARCHITECTURE.md, "Visual contract")
## models   its files with %s for low, medium, high. Those up to the level in use stay in memory while it is driven
## cockpit  another model kept for the driver's view, or ""
## ghost    meshes of the low model that make up the Time Trial ghost
## trial    may drive Time Trial. nitro: has a bottle and a button
## facts    what the garage tells: label, number, unit, share of the bar 0..1. Measured by tests/vehicle_test.gd, bike_test.gd
##          and coach_drive_test.gd; measure again after changing a spec
## race     how rivals drive against it: top speed m/s, then sideways grip, braking and launch in m/s2
## camera, sound, fx: see DEFAULTS

const DEFAULTS := {
	"spec": "", "dims": "", "cockpit": "", "ghost": ["Body"], "trial": true, "nitro": true, "facts": [], "blurb": "",
	"race": {"top": 58.0, "grip": 9.0, "brake": 8.0, "acc": 6.5},
	"camera": {
		"names": ["Chase", "Far chase", "Hood", "Cockpit"],
		"dist": [5.3, 7.6], "height": [1.62, 2.35], ## chase and far chase, m
		"anchor": 1.05, "aim": [0.12, -0.1], ## height looked past, and what is added to it for the two chase views
		"lean": 1.0, ## how much of the body's roll the on-board views take over; below 1 the horizon is steadied
		"chase_lean": 0.0, ## and the chase views
		"show": 1.0, "show_height": 0.0, ## showroom: distance factor, and metres added to camera and target
	},
	"sound": {
		"engine": "eng", "bands": [1000, 2300, 4000, 5800, 7700], "ref": 4000.0, ## files and rpm of audio/src/synth.py
		"loud": [900.0, 7000.0], ## rpm between which it gets louder
		"pops": 4200.0, ## rpm above which lifting off makes the exhaust pop, 0 = never
		"air": false, ## air brakes
		"shift": 1.0, ## pitch of the gear change
		"tyre_load": 3500.0, ## N on a tyre that squeals at full volume
	},
	"fx": {
		"tread": 0.125, ## half the width of a skid mark, m
		"puff": 1.0, ## size of smoke and dust
	},
}

const LIST: Array[Dictionary] = [
	{"id": "car", "name": "Sports Coupe", "blurb": "Rear-wheel drive and a rev-happy V8. The one to beat.",
		"scene": "res://vehicle/vehicle.tscn", "visual": "res://car/car_visual.tscn", "dims": "res://car/car_dims.json",
		"models": "res://car/car_%s.glb", "cockpit": "res://car/car_cockpit.glb",
		"facts": [["Top speed", 295, "km/h", 0.98], ["0 to 100 km/h", 4.7, "s", 0.80], ["Power", 380, "hp", 0.95], ["Weight", 1450, "kg", 0.12]]},
	{"id": "bus", "name": "Touring Coach", "blurb": "Twelve and a half tonnes of diesel. Brake early, turn wide.",
		"scene": "res://vehicle/vehicle.tscn", "spec": "res://vehicle/bus_spec.gd", "visual": "res://bus/bus_visual.tscn", "dims": "res://bus/bus_dims.json",
		"models": "res://bus/bus_%s.glb", "cockpit": "res://bus/bus_cockpit.glb", "nitro": false, "race": {"top": 32.0, "grip": 4.2, "brake": 5.0, "acc": 1.6},
		"facts": [["Top speed", 122, "km/h", 0.41], ["0 to 100 km/h", 30, "s", 0.12], ["Power", 360, "hp", 0.90], ["Weight", 12500, "kg", 1.0]],
		"camera": {"names": ["Chase", "Far chase", "Front", "Driver"], "dist": [13.2, 17.5], "height": [4.7, 6.2], "anchor": 2.3, "aim": [0.2, 0.0], "show": 2.6, "show_height": 1.0},
		"sound": {"engine": "bus", "bands": [600, 1000, 1500, 1950, 2400], "ref": 1500.0, "loud": [600.0, 2100.0], "pops": 0.0, "air": true, "shift": 0.65, "tyre_load": 30000.0},
		"fx": {"tread": 0.24, "puff": 1.45}},
	{"id": "bike", "name": "Sport Twin", "blurb": "Two wheels, quick to lean. Slow down for the bend, not in it.",
		"scene": "res://vehicle/bike.tscn", "visual": "res://bike/bike_visual.tscn", "dims": "res://bike/bike_dims.json",
		"models": "res://bike/bike_%s.glb", "cockpit": "res://bike/bike_high.glb", "ghost": ["Body", "Fork", "Swing", "WheelF", "WheelR", "Rider"], "race": {"top": 56.0, "grip": 8.2, "brake": 7.0, "acc": 7.5},
		"facts": [["Top speed", 254, "km/h", 0.85], ["0 to 100 km/h", 3.4, "s", 1.0], ["Power", 118, "hp", 0.30], ["Weight", 200, "kg", 0.02]],
		"camera": {"names": ["Chase", "Far chase", "Over the bars", "Rider"], "dist": [3.05, 5.0], "height": [1.66, 2.2], "anchor": 1.15, "lean": 0.55, "chase_lean": 0.16, "show": 0.62, "show_height": 0.22},
		"sound": {"engine": "bike", "bands": [1400, 3400, 5600, 7800, 9800], "loud": [1200.0, 9000.0], "pops": 6000.0, "shift": 1.3, "tyre_load": 1350.0},
		"fx": {"tread": 0.055, "puff": 0.8}},
	{"id": "buggy", "name": "Desert Buggy", "blurb": "Long legs, loud pipes and a torn flag. Happiest off the road.",
		"scene": "res://vehicle/vehicle.tscn", "spec": "res://buggy/buggy_spec.gd", "visual": "res://buggy/buggy_visual.tscn", "dims": "res://buggy/buggy_dims.json",
		"models": "res://buggy/buggy_%s.glb", "cockpit": "res://buggy/buggy_cockpit.glb", "race": {"top": 50.0, "grip": 8.2, "brake": 7.5, "acc": 6.0},
		"facts": [["Top speed", 190, "km/h", 0.63], ["0 to 100 km/h", 5.0, "s", 0.77], ["Power", 300, "hp", 0.75], ["Weight", 1100, "kg", 0.09]],
		"camera": {"dist": [6.6, 9.0], "height": [2.7, 3.4], "anchor": 1.25, "aim": [0.2, 0.0], "lean": 0.7, "show": 1.15, "show_height": 0.2},
		"sound": {"engine": "buggy", "bands": [800, 1800, 3000, 4300, 5700], "ref": 3000.0, "loud": [800.0, 6000.0], "pops": 3600.0, "shift": 0.9},
		"fx": {"tread": 0.17, "puff": 1.35}},
	{"id": "formula", "name": "Formula GP", "blurb": "Open wheels, full wings and 13,500 revs. The faster you go, the harder it grips.",
		"scene": "res://vehicle/vehicle.tscn", "spec": "res://formula/formula_spec.gd", "visual": "res://formula/formula_visual.tscn", "dims": "res://formula/formula_dims.json",
		"models": "res://formula/formula_%s.glb", "cockpit": "res://formula/formula_cockpit.glb", "race": {"top": 68.0, "grip": 12.2, "brake": 9.8, "acc": 6.4},
		"facts": [["Top speed", 361, "km/h", 1.0], ["0 to 100 km/h", 2.8, "s", 1.0], ["Power", 854, "hp", 1.0], ["Weight", 798, "kg", 0.06]],
		"camera": {"names": ["Chase", "Far chase", "T-Cam", "Cockpit"], "dist": [5.1, 7.3], "height": [1.38, 2.05], "anchor": 0.86, "aim": [0.10, -0.08], "lean": 0.85, "show": 1.04, "show_height": -0.08},
		"sound": {"engine": "formula", "bands": [2600, 5200, 8000, 10800, 13400], "ref": 8000.0, "loud": [2800.0, 12800.0], "pops": 8600.0, "shift": 1.55, "tyre_load": 3200.0},
		"fx": {"tread": 0.18, "puff": 0.9}},
]

## Entries added by tests.
static var extra: Array[Dictionary] = []


## Vehicles that are really in this build, complete with defaults. Never empty.
static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in LIST + extra:
		if ResourceLoader.exists(e.scene) and ResourceLoader.exists(e.visual):
			out.append(_full(e))
	return out


## Falls back to the car, so an unknown id in a save is harmless.
static func find(id: String) -> Dictionary:
	for e: Dictionary in LIST + extra:
		if e.id == id:
			return _full(e)
	return _full(LIST[0])


## The physics body with its spec and dimensions, not yet in the tree.
static func make(e: Dictionary, scene: PackedScene = null) -> RigidBody3D:
	var v := (scene if scene != null else load(e.scene) as PackedScene).instantiate() as RigidBody3D
	if not str(e.spec).is_empty():
		v.set("spec", (load(e.spec) as GDScript).new())
	if not str(e.dims).is_empty() and "dims_path" in v:
		v.set("dims_path", e.dims)
	return v


## Every model file to hold while the vehicle is driven at this graphics level.
static func model_files(e: Dictionary, tier: int) -> Array[String]:
	var out: Array[String] = []
	for i in clampi(tier, 0, 2) + 1:
		out.append(str(e.models) % ["low", "medium", "high"][i])
	if not str(e.cockpit).is_empty() and not e.cockpit in out:
		out.append(e.cockpit)
	return out


static func _full(e: Dictionary) -> Dictionary:
	var out := DEFAULTS.duplicate(true)
	out.merge(e, true)
	for k: String in ["camera", "sound", "fx"]:
		var part: Dictionary = (DEFAULTS[k] as Dictionary).duplicate(true)
		part.merge(e.get(k, {}), true)
		out[k] = part
	return out
