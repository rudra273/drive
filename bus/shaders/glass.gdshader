shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_back;
// Tinted panes. COLOR.g * 10: 0 windscreen, 1 driver's window, 2 saloon.
uniform float saloon_tint = 0.70;
uniform float screen_tint = 0.30;
uniform float cabin_lamp = 0.0;
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
varying vec3 opos;
varying float lie;
varying flat float tint;
void vertex() {
	opos = VERTEX;
	lie = dirt_lie(VERTEX, NORMAL) * 0.8;
	tint = COLOR.g < 0.05 ? screen_tint : (COLOR.g < 0.15 ? screen_tint + 0.08 : saloon_tint);
}
void fragment() {
	float nv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float f = pow(1.0 - nv, 5.0);
	ALBEDO = vec3(0.004, 0.006, 0.007);
	METALLIC = 0.0;
	SPECULAR = 0.75;
	ROUGHNESS = 0.02;
	ALPHA = clamp(mix(tint * (1.0 - 0.25 * cabin_lamp), 1.0, f), 0.0, 1.0);
	vec2 dust = dirt_cover(lie, opos, 0.0) * vec2(0.6, 1.0);
	if (tint < 0.35) {                   // two swept fans stay clean on the windscreen
		vec2 a = opos.xy - vec2(opos.x < -0.02 ? -0.95 : 0.06, 1.28);
		dust.x *= mix(0.12, 1.0, smoothstep(0.82, 0.88, length(a)));
	}
	ALBEDO = mix(ALBEDO, dirt_col * dust.y, dust.x);
	ROUGHNESS = mix(ROUGHNESS, 0.9, min(1.0, dust.x * 1.4));
	SPECULAR *= 1.0 - 0.8 * dust.x;
	ALPHA = mix(ALPHA, 1.0, dust.x);
	EMISSION = vec3(0.0);
	GROUND_REFLECTION(normalize(NORMAL), 0.0)
}
