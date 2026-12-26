class_name NatureKit
## Helpers for worlds/kit_nature. The kit's materials are shared by all pieces; every distance ring needs its own copy, because the ring is a uniform.
const K := "res://worlds/kit_nature/"
static var _copies := {}

## Material `surface` ("village", "veg" or "impostor") for one ring lo..hi metres. last = no further version follows. Same ring, same copy.
static func material(surface: String, lo: float, hi: float, last: bool) -> ShaderMaterial:
	var key := "%s_%.1f_%.1f_%s" % [surface, lo, hi, last]
	if not _copies.has(key):
		var m: ShaderMaterial = (load(K + surface + ".tres") as ShaderMaterial).duplicate()
		m.set_shader_parameter("lod_lo", lo)
		m.set_shader_parameter("lod_hi", hi)
		m.set_shader_parameter("lod_last", 1.0 if last else 0.0)
		_copies[key] = m
	return _copies[key]

## All ring materials handed out so far, to set cam_pos, light_map, lamps, sun_sel and the like on them.
static func materials() -> Array: return _copies.values()

static func clear() -> void: _copies.clear()

## Seed for the paint colour and the lit windows of building number i.
static func seed_of(i: int) -> float: return float((i * 97) % 255 + 1) / 255.0
