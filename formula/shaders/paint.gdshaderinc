// Formula GP paint: clear lacquer over the team colours. The pattern, numbers and lettering are in livery.gdshaderinc.
// COLOR = (shade, zone / 4): 0 body, 1 wing ends, 2 accent parts.
#define REFL_SOFT 2.4
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
#include "res://formula/shaders/livery.gdshaderinc"
uniform vec3 base_color : source_color = vec3(0.62, 0.02, 0.03);
uniform vec3 flop_color : source_color = vec3(0.24, 0.005, 0.01);
uniform vec3 accent_color : source_color = vec3(0.90, 0.90, 0.88);
uniform float metal = 0.55;
uniform float rough = 0.34;
uniform float coat = 1.0;
uniform float flake = 0.65;

varying vec3 opos;
varying vec3 onrm;
varying float ao_v;
varying float zone_v;
varying vec3 flake_n;
varying float spark;
varying float base_k;
varying float coat_k;
varying float lie;
varying float dust_k;

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
	ao_v = COLOR.r;
	zone_v = COLOR.g;
	lie = dirt_lie(VERTEX, NORMAL);
}

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float nv = clamp(dot(n, VIEW), 0.0, 1.0);
	float px = max(length(dFdx(opos)), length(dFdy(opos))) + 0.0004;
	vec4 look = livery(opos, normalize(onrm), zone_v * 4.0, base_color, accent_color, px);
	float bare_carbon = look.a;
	vec3 col = look.rgb * mix(vec3(1.0), flop_color / max(base_color, vec3(0.02)), 0.55 * (1.0 - smoothstep(0.05, 0.70, nv)) * clamp(1.0 - distance(look.rgb, base_color) * 12.0, 0.0, 1.0));
	col = mix(col, vec3(0.022, 0.023, 0.026), bare_carbon);

	flake_n = n;
	spark = 0.0;
#ifdef FULL
	float fade = flake * (1.0 - smoothstep(0.0005, 0.0020, px));
	if (fade > 0.01) {
		vec3 cell = floor(opos * 1000.0);
		float h1 = hash31(cell);
		float h2 = hash31(cell + 17.0);
		flake_n = normalize(n + vec3(h1 - 0.5, h2 - 0.5, fract(h1 * 7.0 + h2) - 0.5) * 0.42 * fade);
		col *= 1.0 + (h2 - 0.45) * 0.36 * fade;
		spark = fade;
	}
#endif
	float open = smoothstep(0.05, 0.60, ao_v);
	ALBEDO = col * mix(0.03, 1.0, open);
	METALLIC = metal * 0.55 * coat * open * (1.0 - bare_carbon);
	ROUGHNESS = aa_rough(mix(mix(rough, 0.10, coat), 0.30, bare_carbon), n);
	SPECULAR = mix(0.45, 0.75, coat) * open;
	EMISSION = vec3(0.0);
	base_k = metal * (1.0 - bare_carbon);
	coat_k = coat * (1.0 - 0.6 * bare_carbon);
	AO = ao_v;
	AO_LIGHT_AFFECT = 0.5;

	vec2 dust = dirt_cover(lie, opos, 0.0);
	dust_k = dust.x;
	float bare = 1.0 - dust.x;
	ALBEDO = mix(ALBEDO, dirt_col * dust.y * mix(0.3, 1.0, open), dust.x);
	METALLIC *= bare;
	ROUGHNESS = mix(ROUGHNESS, 0.95, min(1.0, dust.x * 1.5));
	SPECULAR *= 0.15 + 0.85 * bare;
	base_k *= bare;
	coat_k *= bare * bare;
	spark *= bare;
	GROUND_REFLECTION(n, ao_v)
}

float ggx(float nh, float a) {
	float a2 = a * a;
	float d = (nh * a2 - nh) * nh + 1.0;
	return a2 / (3.14159 * d * d);
}

void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		float back = max(-dot(VIEW, LIGHT), 0.0);
		float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		edge *= edge * edge;
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * back * back * edge * smoothstep(-0.30, 0.30, dot(NORMAL, LIGHT)) * mix(vec3(0.05), ALBEDO * 0.5 + 0.05, dust_k);
	}
	if (nl > 0.0) {
		vec3 h = normalize(VIEW + LIGHT);
		float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
		vec3 e = LIGHT_COLOR * ATTENUATION * nl;
		float nh = clamp(dot(flake_n, h), 0.0, 1.0);
		DIFFUSE_LIGHT += e * (1.0 - base_k * 0.75) / 3.14159;
		float fv = 0.25 / max(lh * lh, 0.12);
		float base = ggx(nh, rough * rough + 0.06) * fv * base_k * 0.62;
		vec3 s = ALBEDO * base * (1.0 + spark * 1.5);
		float f = 0.045 + 0.955 * pow(1.0 - lh, 5.0);
		s += vec3(min(ggx(clamp(dot(NORMAL, h), 0.0, 1.0), 0.022), 900.0) * fv * f * coat_k);
		SPECULAR_LIGHT += e * s * SPECULAR_AMOUNT;
	}
}
