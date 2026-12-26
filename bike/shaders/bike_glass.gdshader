shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_back;
// Lightly smoked screen. The rider has to see through it, so dust stays thin.
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
uniform float density = 0.30;
varying vec3 opos;
varying float lie;
void vertex() {
	opos = VERTEX;
	lie = dirt_lie(VERTEX, NORMAL) + 0.10;
}
void fragment() {
	float nv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	ALBEDO = vec3(0.004, 0.005, 0.007);
	METALLIC = 0.0;
	SPECULAR = 0.55;
	ROUGHNESS = 0.03;
	ALPHA = mix(density, 0.85, pow(1.0 - nv, 4.0));
	vec2 dust = dirt_cover(lie, opos, 0.0) * vec2(0.35, 1.0);
	ALBEDO = mix(ALBEDO, dirt_col * dust.y, dust.x);
	ROUGHNESS = mix(ROUGHNESS, 0.9, min(1.0, dust.x * 1.4));
	ALPHA = mix(ALPHA, 1.0, dust.x);
	EMISSION = vec3(0.0);
	GROUND_REFLECTION(normalize(NORMAL), 0.0)
}
