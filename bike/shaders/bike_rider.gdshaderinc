// Suit, gloves, boots and helmet in one draw. COLOR.g: 0 leather suit, 0.5 gloves and boots, 1 lacquered helmet.
// The map holds which colour goes where (R second colour, G light colour, both = visor), B darkens seams.
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
uniform sampler2D map : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D bumps : hint_roughness_normal, filter_linear_mipmap, repeat_disable;
uniform vec3 suit_color : source_color = vec3(0.10);
uniform vec3 accent_color : source_color = vec3(0.6, 0.02, 0.02);
uniform vec3 light_color : source_color = vec3(0.82);
uniform vec3 shell_color : source_color = vec3(0.12);
uniform float bump = 1.0;
varying vec3 opos;
varying float ao_v;
varying float kind;
varying float lie;
void vertex() {
	opos = VERTEX;
	ao_v = COLOR.r;
	kind = COLOR.g;
	lie = dirt_lie(VERTEX, NORMAL) * 0.8;
}
void fragment() {
	vec3 t = texture(map, UV).rgb;
	float visor = min(t.r, t.g);
	float shell = step(0.75, kind);
	float hard = max(t.r, t.g) * step(0.25, kind) * (1.0 - shell);      // sliders and guards on gloves and boots
	vec3 col = mix(suit_color * mix(1.0, 0.65, step(0.25, kind)), shell_color, shell);
	col = mix(col, accent_color, t.r - visor);
	col = mix(col, light_color, t.g - visor);
	col = mix(col, vec3(0.006, 0.007, 0.009), visor);
	ALBEDO = col * mix(0.25, 1.0, t.b);
#ifdef FULL
	NORMAL_MAP = texture(bumps, UV).xyz;
	NORMAL_MAP_DEPTH = bump;
#endif
	float r = mix(0.50, 0.33, hard);
	r = mix(r, mix(0.16, 0.05, visor), shell);
	ROUGHNESS = aa_rough(mix(0.75, r, t.b), normalize(NORMAL));
	METALLIC = 0.0;
	SPECULAR = mix(0.45, 0.65, shell) * smoothstep(0.02, 0.5, ao_v);
	float nv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	AO = ao_v;
	AO_LIGHT_AFFECT = 0.45;
	EMISSION = vec3(0.0);
	vec2 dust = dirt_cover(lie, opos, 0.0) * vec2(mix(0.8, 0.45, shell), 1.0);
	ALBEDO = mix(ALBEDO, dirt_col * dust.y, dust.x);
	ROUGHNESS = mix(ROUGHNESS, 0.95, min(1.0, dust.x * 1.4));
	SPECULAR *= 1.0 - 0.85 * dust.x;
	GROUND_REFLECTION(normalize(NORMAL), ao_v)
}
