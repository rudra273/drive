// Bus paint: clear lacquer over a solid or lightly metallic base, with a two-shape livery, shut lines and lettering drawn from
// signed-distance maps, so every edge stays sharp however close the camera is. FULL is the medium/high tier.
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
uniform vec3 base_color : source_color = vec3(0.8);
uniform vec3 color_a : source_color = vec3(0.1, 0.2, 0.5);
uniform vec3 color_b : source_color = vec3(0.9, 0.5, 0.1);
uniform vec3 letter_color : source_color = vec3(0.1);
uniform float letters = 1.0;
uniform float metal = 0.1;
uniform float rough = 0.42;
uniform float coat = 1.0;
uniform sampler2D livery : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;   // R, G: shapes A and B, front to rear
uniform sampler2D detail : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;   // R shut lines, G lettering, B handles; once round the bus
varying vec3 opos;
varying float ao_v;
varying float lie;
varying float dust_k;
varying float base_k;

void vertex() {
	opos = VERTEX;
	ao_v = COLOR.r;
	lie = dirt_lie(VERTEX, NORMAL);
}

float cover(float sd, float px) { return clamp(sd / max(px, 0.002) + 0.5, 0.0, 1.0); }   // metres from an edge -> 0..1

void fragment() {
	vec3 n = normalize(NORMAL);
	float px = max(length(dFdx(opos)), length(dFdy(opos)));
	vec2 lv = texture(livery, vec2(abs(UV.x - 0.5) * 2.0, 1.0 - UV.y)).rg;
	vec4 dt = texture(detail, vec2(UV.x, 1.0 - UV.y));
	vec3 col = mix(base_color, color_a, cover((lv.r - 0.5) * 0.30, px));
	col = mix(col, color_b, cover((lv.g - 0.5) * 0.30, px));
	col = mix(col, letter_color, cover((dt.g - 0.5) * 0.09, px) * letters);
	float w = max(0.0045, px * 0.7);
	float gap = (1.0 - smoothstep(w * 0.6, w * 0.6 + px + 0.001, dt.r * 0.08)) * min(1.0, 0.0045 / w + 0.12);
	float knob = cover((dt.b - 0.5) * 0.09, px);
	float open = smoothstep(0.05, 0.5, ao_v);
	ALBEDO = mix(col, vec3(0.015), max(gap * 0.92, knob * 0.9)) * mix(0.25, 1.0, open);
	base_k = metal * (1.0 - knob);
	METALLIC = metal * 0.2;
	ROUGHNESS = aa_rough(mix(rough, 0.05, coat), n);
	SPECULAR = mix(0.4, 0.6, coat) * open * (1.0 - gap);
	EMISSION = vec3(0.0);
	AO = ao_v;
	AO_LIGHT_AFFECT = 0.35;
	vec2 dust = dirt_cover(lie, opos, 0.0);
	dust_k = dust.x;
	float bare = 1.0 - dust.x;
	ALBEDO = mix(ALBEDO, dirt_col * dust.y, dust.x);
	METALLIC *= bare;
	ROUGHNESS = mix(ROUGHNESS, 0.95, min(1.0, dust.x * 1.5));
	SPECULAR *= 0.15 + 0.85 * bare;
	base_k *= bare;
	GROUND_REFLECTION(n, ao_v)
}

#ifdef FULL
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {      // sun behind the bus: a thin bright edge
		float back = max(-dot(VIEW, LIGHT), 0.0);
		float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		edge *= edge * edge;
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * back * back * edge * smoothstep(-0.30, 0.30, dot(NORMAL, LIGHT)) * mix(vec3(0.05), ALBEDO * 0.5 + 0.05, dust_k);
	}
	if (nl > 0.0) {
		vec3 h = normalize(VIEW + LIGHT);
		float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
		float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
		vec3 e = LIGHT_COLOR * ATTENUATION * nl;
		DIFFUSE_LIGHT += e / 3.14159;
		float fv = 0.25 / max(lh * lh, 0.12);
		float a2 = 0.05;
		float d = (nh * a2 - nh) * nh + 1.0;
		vec3 s = ALBEDO * (a2 / (3.14159 * d * d)) * fv * base_k;              // broad glow of the base coat
		float f = 0.045 + 0.955 * pow(1.0 - lh, 5.0);
		a2 = 0.0009;
		d = (nh * a2 - nh) * nh + 1.0;
		s += vec3(min(a2 / (3.14159 * d * d), 500.0) * fv * f * coat * (1.0 - dust_k) * (1.0 - dust_k));      // the sun in the lacquer
		SPECULAR_LIGHT += e * s * SPECULAR_AMOUNT;
	}
}
#endif
