extends Node
## Autoload "Settings": persisted user options. Emits `changed` after any set_value().
signal changed(key: String)
const PATH := "user://settings.cfg"
## quality: -1 auto, 0 low, 1 medium, 2 high
var values := {
	"quality": -1, "control": "wheel", "steer_sens": 1.0, "auto_gears": true,
	"abs": true, "tc": true, "esc": true, "camera": 0, "paint": 0, "time": 0,
	"master_vol": 0.9, "haptics": true, "units_kmh": true, "show_fps": false, "best_lap": 0.0,
	"mode": "free", "fps30": false, "engine_vol": 1.0, "tilt_zero": 0.0, "tilt_invert": false,
	"auto_tier": -1, "seen_help": false,
}
var _defaults := values.duplicate(true)
var _path := PATH
## Suffix for every other per-device save file, so tests never touch real saves.
var profile := ""
## Tier actually in use (0..2); game/quality.gd resolves "auto" to it.
var tier := 1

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

func _read() -> void:
	var c := ConfigFile.new()
	if c.load(_path) == OK:
		for k in values:
			var v: Variant = c.get_value("s", k, values[k])
			if typeof(v) == typeof(values[k]):
				values[k] = v

func get_value(k: String) -> Variant:
	return values[k]

func set_value(k: String, v: Variant) -> void:
	if values.get(k) == v:
		return
	values[k] = v
	var c := ConfigFile.new()
	for q in values:
		c.set_value("s", q, values[q])
	c.save(_path)
	changed.emit(k)
