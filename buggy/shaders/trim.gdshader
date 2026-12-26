shader_type spatial;
// Bumpers, tubes, pipes, springs, plastic: the palette index in UV.x picks colour, roughness, metalness and how rusty it gets.
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
uniform sampler2D wear_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 pal[16];     // rgb (linear), roughness
uniform vec4 pal_m[16];   // metalness, rust 0..1, heat tint
uniform float wear = 0.6;
varying flat vec4 pv;
varying flat vec4 pm;
varying vec3 opos;
varying float ao_v;
varying float lie;
varying vec3 onrm;
void vertex() {
	int i = clamp(int(UV.x), 0, 15);
	pv = pal[i];
	pm = pal_m[i];
	opos = VERTEX;
	ao_v = COLOR.r;
	onrm = NORMAL;
	lie = dirt_lie(VERTEX, NORMAL);
}
void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 w = texture(wear_tex, (abs(onrm.x) > 0.7 ? opos.zy : abs(onrm.y) > 0.7 ? opos.xz : opos.xy + vec2(0.0, opos.z)) * 0.9).rgb;
	if (pv.r > 0.35 && pm.x < 0.1) w = vec3(1.0, 0.0, 0.7);      // number plate and lettering stay readable
	float rust = smoothstep(0.0, 0.10, pm.y * (0.25 + 0.55 * wear) - w.r * 0.8 - 0.2 * w.b);
	vec3 col = pv.rgb * (0.84 + 0.32 * w.b);
	col = mix(col, col * vec3(1.0, 0.72, 0.48), pm.z * w.r);
	col = mix(col, mix(vec3(0.045, 0.017, 0.009), vec3(0.22, 0.075, 0.022), w.b), rust);
	ALBEDO = col;
	ROUGHNESS = aa_rough(mix(pv.a + 0.22 * w.b * pm.y + 0.15 * w.g * pm.x, 0.85, rust), n);
	METALLIC = pm.x * (1.0 - rust);
	SPECULAR = 0.5 * smoothstep(0.05, 0.5, ao_v);
	vec2 dust = dirt_cover(lie, opos, 0.0);
	ALBEDO = mix(ALBEDO, dirt_col * dust.y, dust.x);
	ROUGHNESS = mix(ROUGHNESS, 0.95, min(1.0, dust.x * 1.5));
	METALLIC *= 1.0 - dust.x;
	SPECULAR *= 1.0 - 0.85 * dust.x;
	AO = ao_v * ao_v;
	AO_LIGHT_AFFECT = 0.4;
	EMISSION = vec3(0.0);
	GROUND_REFLECTION(n, ao_v)
}
