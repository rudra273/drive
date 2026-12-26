shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_back;
uniform float density = 0.62;
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
varying vec3 opos;
varying float lie;
void vertex() {
	opos = VERTEX;
	lie = dirt_lie(VERTEX, NORMAL) + 0.10;
}
void fragment() {
	float nv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float f = pow(1.0 - nv, 5.0);
	ALBEDO = vec3(0.003, 0.004, 0.005);
	METALLIC = 0.0;
	SPECULAR = 0.75;
	ROUGHNESS = 0.02;
	ALPHA = clamp(mix(density, 1.0, f), 0.0, 1.0);
	vec2 dust = dirt_cover(lie, opos, 0.0) * vec2(0.6, 1.0);   // the driver still has to see out
	ALBEDO = mix(ALBEDO, dirt_col * dust.y, dust.x);
	ROUGHNESS = mix(ROUGHNESS, 0.9, min(1.0, dust.x * 1.4));
	SPECULAR *= 1.0 - 0.8 * dust.x;
	ALPHA = mix(ALPHA, 1.0, dust.x);
	EMISSION = vec3(0.0);
	GROUND_REFLECTION(normalize(NORMAL), 0.0)
}
