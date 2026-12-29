extends Node
## Autoload "Settings": persisted user options. Emits `changed` after any set_value().
signal changed(key: String)
const PATH := "user://settings.cfg"
## quality: -1 auto, 0 low, 1 medium, 2 high, 3 ultra (strong devices only). fps: 30, 60, 90 or 120, as far as the screen goes
var values := {
	"quality": -1, "control": "wheel", "steer_side": "right", "steer_sens": 1.0, "auto_gears": true,
	"abs": true, "tc": true, "esc": true, "camera": 0, "paint": 0, "time": 0,
	"master_vol": 0.9, "haptics": true, "units_kmh": true, "show_fps": false, "best_lap": 0.0,
	"mode": "free", "fps": 60, "engine_vol": 1.0, "tilt_zero": 0.0, "tilt_invert": false,
	"auto_tier": -1, "seen_help": false, "camera_shake": true, "keep_clean": false, "traffic": true,
	"vehicle": "car", "vehicle_paint": {},
	"world": "coast", "world_time": {}, "world_best": {}, "world_loading": "",
	"prepare": "start", ## the other worlds' shaders: "start" behind the first loading screen, "menu" quietly in the menu (game/shader_prep.gd)
	"welcomed": false,
	"race_level": 1, "race_best": {},
	"journeys": {}, "journey_best": {}, ## by id: a journey under way (game/journey.gd save()), and {time, points, runs} of finished ones
}
var _defaults := values.duplicate(true)
var _path := PATH
## Suffix for every other per-device save file, so tests never touch real saves.
var profile := ""
## Tier actually in use (0..2); game/quality.gd resolves "auto" to it.
var tier := 1
## On top of tier 2: a sharper picture, detailed trees and shadows further out.
var ultra := false

func _enter_tree() -> void:
	_read()

## Switches to a separate save (tests only). Resets values to defaults, then loads that profile.
func use_profile(p: String) -> void:
	profile = p
	_path = PATH if p.is_empty() else "user://settings_%s.cfg" % p
	values = _defaults.duplicate(true)
	_read()

func save_path(base: String) -> String:
	return "user://%s%s.dat" % [base, "" if profile.is_empty() else "_" + profile]

# Per world and per vehicle. The coast and the car keep the keys and the lap files they had before there were others.

## Chosen time of day, or `fallback` when this world was never opened.
func time_of(world: String, fallback: int = 0) -> int:
	return int(values["time"]) if world == "coast" else int((values["world_time"] as Dictionary).get(world, fallback))

func set_time_of(world: String, i: int) -> void:
	_set_of("time", "world_time", world, i)

func best_of(world: String, vehicle: String = "car") -> float:
	var k := _record(world, vehicle)
	return float(values["best_lap"]) if k == "coast" else float((values["world_best"] as Dictionary).get(k, 0.0))

func set_best_of(world: String, t: float, vehicle: String = "car") -> void:
	_set_of("best_lap", "world_best", _record(world, vehicle), t)

func lap_file(world: String, vehicle: String = "car") -> String:
	var k := _record(world, vehicle)
	return save_path("best_lap" if k == "coast" else "best_lap_" + k)

## Name of a record: just the world for the car, as in saves from before there were other vehicles.
static func _record(world: String, vehicle: String) -> String:
	return world if vehicle == "car" else "%s@%s" % [vehicle, world]

## Best race so far: {place, time}, or {} without one. Kept per world, vehicle and difficulty (0 easy .. 2 hard).
func race_best(world: String, vehicle: String, level: int) -> Dictionary:
	return (values["race_best"] as Dictionary).get("%s:%d" % [_record(world, vehicle), level], {})

## Stores the result if it beats the one before: a better place first, then a better time. True when it does.
func set_race_best(world: String, vehicle: String, level: int, place: int, time: float) -> bool:
	var old := race_best(world, vehicle, level)
	if not old.is_empty() and (place > int(old.place) or (place == int(old.place) and time >= float(old.time))):
		return false
	var d := (values["race_best"] as Dictionary).duplicate()
	d["%s:%d" % [_record(world, vehicle), level]] = {"place": place, "time": time}
	set_value("race_best", d)
	return true

## Keeps where a journey stands; {} forgets it.
func set_journey(id: String, saved: Dictionary) -> void:
	var d := (values["journeys"] as Dictionary).duplicate()
	if saved.is_empty():
		d.erase(id)
	else:
		d[id] = saved
	set_value("journeys", d)

func journey(id: String) -> Dictionary:
	return (values["journeys"] as Dictionary).get(id, {})

## Counts a finished journey. True when it beats the ones before: more points, or as many in less time.
func set_journey_best(id: String, points: int, time: float) -> bool:
	var d := (values["journey_best"] as Dictionary).duplicate()
	var old: Dictionary = d.get(id, {})
	var better: bool = old.is_empty() or points > int(old.points) or (points == int(old.points) and time < float(old.time))
	d[id] = {"time": time if better else old.time, "points": points if better else old.points, "runs": int(old.get("runs", 0)) + 1}
	set_value("journey_best", d)
	return better

func paint_of(vehicle: String) -> int:
	return int(values["paint"]) if vehicle == "car" else int((values["vehicle_paint"] as Dictionary).get(vehicle, 0))

func set_paint_of(vehicle: String, i: int) -> void:
	if vehicle == "car":
		set_value("paint", i)
		return
	var d := (values["vehicle_paint"] as Dictionary).duplicate()
	d[vehicle] = i
	set_value("vehicle_paint", d)

func _set_of(coast_key: String, key: String, world: String, v: Variant) -> void:
	if world == "coast":
		set_value(coast_key, v)
		return
	var d := (values[key] as Dictionary).duplicate()
	d[world] = v
	set_value(key, d)

func _read() -> void:
	var c := ConfigFile.new()
	if c.load(_path) == OK:
		for k in values:
			var v: Variant = c.get_value("s", k, values[k])
			if typeof(v) == typeof(values[k]):
				values[k] = v
		if c.get_value("s", "fps30", false) and not c.has_section_key("s", "fps"): # saves from before 1.1
			values.fps = 30

func get_value(k: String) -> Variant:
	return values[k]

func set_value(k: String, v: Variant) -> void:
	if values.get(k) == v:
		return
	values[k] = v
	_write()
	changed.emit(k)

## Several at once, written to storage once.
func set_values(all: Dictionary) -> void:
	var new: Array = all.keys().filter(func(k: String) -> bool: return values.get(k) != all[k])
	if new.is_empty():
		return
	values.merge(all, true)
	_write()
	for k: String in new:
		changed.emit(k)

func _write() -> void:
	var c := ConfigFile.new()
	for q in values:
		c.set_value("s", q, values[q])
	c.save(_path)
