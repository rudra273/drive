extends RefCounted
## Gives materials made with kit.gdshaderinc (traffic, people) the light and haze of an open world, as worlds/city/city_blocks.gd does for its own.

const HAZE: Array[StringName] = [&"dust_layer", &"dust_col", &"dust_sun", &"to_sun"]

## Again after every change of the time of day. The world itself keeps the haze going from then on.
static func suit(world: Node3D, mats: Array[ShaderMaterial]) -> void:
	var lit: Variant = world.get("_lit")
	if not lit is Array or (lit as Array).is_empty():
		return
	var tod: Dictionary = world.TOD[world._tod]
	var night := int(tod.pano) < 0
	var fog: Color = tod.fogc
	var hor := Vector3(fog.r, fog.g, fog.b)
	for m in mats:
		if not m in lit:
			(lit as Array).append(m)
		for k in HAZE:
			m.set_shader_parameter(k, (lit[0] as ShaderMaterial).get_shader_parameter(k))
		m.set_shader_parameter(&"lamps", tod.lamps)
		m.set_shader_parameter(&"sky_top", Vector3(0.035, 0.042, 0.08) if night else Vector3(0.25, 0.46, 0.76).lerp(hor * 0.8, 0.3))
		m.set_shader_parameter(&"sky_hor", Vector3(0.20, 0.155, 0.165) if night else hor * 1.05)
		m.set_shader_parameter(&"night_amb", Vector3(0.108, 0.110, 0.150))
