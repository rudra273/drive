// Car paint: a mirror-sharp lacquer (the built-in lobe, which also samples the sky) over a coloured metallic base coat
// whose broad highlight and flake sparkle are added per light. FULL is the medium/high tier.
#define REFL_SOFT 2.6      // the lacquer mirrors softer than glass
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
uniform vec3 base_color : source_color = vec3(0.45, 0.01, 0.015);
uniform vec3 flop_color : source_color = vec3(0.2, 0.0, 0.01);   // colour at grazing angles
uniform vec3 stripe_color : source_color = vec3(0.02);
uniform float stripe = 0.0;
uniform float metal = 0.55;      // strength of the metallic base highlight
uniform float rough = 0.38;      // its width; also the surface roughness of matte paint
uniform float coat = 1.0;
uniform float flake = 0.6;
varying vec3 opos;
varying float ao_v;
uniform float tail = 0.0;
uniform float brake = 0.0;
varying vec3 flake_n;
varying float spark;
varying float base_k;
varying float coat_k;
varying float lie;
varying float dust_k;
const vec4 REAR = vec4(0.585, 0.720, 0.90, 0.93);
const vec4 GRILLE = vec4(0.165, 0.335, 0.50, 0.60);      // bottom, top, half width at the bottom and top

void vertex() {
	opos = VERTEX;
	ao_v = COLOR.r;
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
	vec3 col = mix(flop_color, base_color, smoothstep(0.05, 0.8, nv));
	float px = max(length(dFdx(opos)), length(dFdy(opos)));
	float sx = abs(abs(opos.x) - 0.17);
	float st = 1.0 - smoothstep(0.105 - px, 0.105 + px, sx);
	float pin = 1.0 - smoothstep(0.006 - px * 0.5, 0.006 + px * 0.5, abs(abs(opos.x) - 0.30));
	col = mix(col, stripe_color, max(st, pin) * stripe);
	flake_n = n;
	spark = 0.0;
#ifdef FULL
	// metal flake: random facet tilt per 1 mm cell, gone before it can alias
	float fade = flake * (1.0 - smoothstep(0.0005, 0.0020, px));
	if (fade > 0.01) {
		vec3 cell = floor(opos * 1000.0);
		float h1 = hash31(cell);
		float h2 = hash31(cell + 17.0);
		flake_n = normalize(n + vec3(h1 - 0.5, h2 - 0.5, fract(h1 * 7.0 + h2) - 0.5) * 0.45 * fade);
		col *= 1.0 + (h2 - 0.45) * 0.4 * fade;
		spark = fade;
	}
#endif
	// base coat facing the sky picks up more light than plain diffuse: approximates the blurry metallic reflection
	float open = smoothstep(0.05, 0.6, ao_v);         // panel gaps and hems: no light, no reflection
	ALBEDO = col * mix(0.02, 1.0, open);
	METALLIC = metal * 0.85 * coat * open;        // the flakes mirror sky, trees and road in the paint's own colour
	ROUGHNESS = aa_rough(mix(rough, 0.035, coat), n);
	SPECULAR = mix(0.4, 1.0, coat) * open;
	EMISSION = vec3(0.0);
	base_k = metal;
	coat_k = coat;
	// lower front intake: louvres drawn into the nose panel
	if (opos.z < -1.95 && opos.y < 0.42) {
		vec2 q = vec2(abs(opos.x), opos.y);
		float t = clamp((q.y - GRILLE.x) / (GRILLE.y - GRILLE.x), 0.0, 1.0);
		vec2 d = vec2(q.x - mix(GRILLE.z, GRILLE.w, t), abs(q.y - 0.5 * (GRILLE.x + GRILLE.y)) - 0.5 * (GRILLE.y - GRILLE.x));
		float sd = length(max(d + 0.03, 0.0)) + min(max(d.x, d.y) + 0.03, 0.0) - 0.03;
		float in_g = 1.0 - smoothstep(-px, px, sd);
		if (in_g > 0.0) {
			float ph = fract((q.y - GRILLE.x) / 0.030);
			float blade = smoothstep(0.42, 0.50, ph) * (1.0 - smoothstep(0.90, 0.98, ph));
			blade *= 1.0 - smoothstep(0.004, 0.012, px);
			float rib = 1.0 - smoothstep(0.006 - px, 0.006 + px, abs(fract(q.x / 0.19 + 0.5) - 0.5) * 0.19);
			float lip = smoothstep(-0.012, -0.009, sd);
			float depth = mix(0.25, 1.0, smoothstep(GRILLE.y, GRILLE.x, q.y));     // shaded under the top edge
			vec3 g = mix(vec3(0.0015), vec3(0.035) * depth, max(blade, rib * 0.7));
			g = mix(g, vec3(0.02), lip);
			ALBEDO = mix(ALBEDO, g, in_g);
			METALLIC = mix(METALLIC, 0.0, in_g);
			ROUGHNESS = mix(ROUGHNESS, mix(0.5, 0.12, lip), in_g);
			SPECULAR = mix(SPECULAR, max(lip, blade * 0.6) * 0.5, in_g);
			base_k = metal * (1.0 - in_g);
			coat_k = coat * (1.0 - in_g * (1.0 - lip * 0.8));
		}
	}
	AO = ao_v;
	AO_LIGHT_AFFECT = 0.35;
	vec3 lamp = vec3(0.0);
	float wipe = 1.0;
	if (opos.z > 1.5 && opos.y > 0.40 && opos.y < 0.80) {
		float ax = abs(opos.x);
		float a = max(px, 0.0004);
		// bumper cut line
		float cut = (1.0 - smoothstep(0.003, 0.003 + a * 1.5, abs(opos.y - REAR.x + 0.045))) * min(1.0, 0.005 / a);
		ALBEDO *= 1.0 - 0.9 * cut;
		SPECULAR *= 1.0 - cut;
		METALLIC *= 1.0 - cut;
		// gloss-black fascia with the light bar, lamp clusters and an engine-bay vent
		float t = clamp((opos.y - REAR.x) / (REAR.y - REAR.x), 0.0, 1.0);
		vec2 d = vec2(ax - mix(REAR.z, REAR.w, t), abs(opos.y - 0.5 * (REAR.x + REAR.y)) - 0.5 * (REAR.y - REAR.x));
		float sd = length(max(d + 0.025, 0.0)) + min(max(d.x, d.y) + 0.025, 0.0) - 0.025;
		float in_f = 1.0 - smoothstep(-a, a, sd);
		if (in_f > 0.0) {
			float w = max(0.0045, a * 0.75);
			float gain = 0.0045 / w;
			float bar = (1.0 - smoothstep(w, w + a, abs(opos.y - REAR.y + 0.028))) * (1.0 - smoothstep(0.86, 0.87, ax)) * gain;
			// three raked blades per side
			float in_c = smoothstep(0.575, 0.575 + a, ax - (opos.y - REAR.x) * 0.55) * (1.0 - smoothstep(0.855, 0.86 + a, ax));
			float row = (opos.y - REAR.x - 0.020) / 0.031;
			float rf = abs(fract(row) - 0.5) * 0.031;
			float bw = max(0.0075, a * 0.6);
			float blade = in_c * step(0.0, row) * step(row, 3.0) * (1.0 - smoothstep(bw, bw + a, rf)) * min(1.0, 0.0075 / bw + 0.25);
			float dots = 0.75 + 0.25 * smoothstep(0.1, 0.25, abs(fract(ax * 60.0) - 0.5)) * (1.0 - smoothstep(0.002, 0.006, a));
			// vent slats between the clusters
			float vent = 1.0 - smoothstep(0.525, 0.525 + a, ax - (opos.y - REAR.x) * 0.55);
			vent *= smoothstep(REAR.x + 0.016, REAR.x + 0.016 + a, opos.y) * (1.0 - smoothstep(REAR.y - 0.056, REAR.y - 0.056 + a, opos.y));
			float sl = abs(fract(opos.y / 0.017) - 0.5) * 2.0;
			float slat = smoothstep(0.35, 0.55, sl) * (1.0 - smoothstep(0.003, 0.009, a)) + 0.3 * smoothstep(0.003, 0.009, a);
			vec3 g = mix(vec3(0.006), mix(vec3(0.001), vec3(0.05), slat), vent);
			g = mix(g, vec3(0.10, 0.003, 0.004), max(blade, bar) * 0.8);
			ALBEDO = mix(ALBEDO, g, in_f);
			METALLIC = mix(METALLIC, 0.0, in_f);
			ROUGHNESS = mix(ROUGHNESS, mix(0.06, 0.5, vent), in_f);
			SPECULAR = mix(SPECULAR, mix(0.5, 0.25, vent), in_f);
			base_k *= 1.0 - in_f;
			coat_k *= 1.0 - in_f * vent;
			wipe = 1.0 - 0.6 * in_f;            // the lamps stay readable
			lamp = vec3(1.0, 0.0, 0.0) * in_f * (bar * (0.65 + tail * 0.35 + brake * 0.6) + blade * dots * (0.28 + tail * 0.35 + brake * 0.95));
			lamp += vec3(0.14, 0.0, 0.0) * brake * in_f * in_c;
		}
	}
	vec2 dust = dirt_cover(lie, opos, 0.0) * vec2(wipe, 1.0);
	dust_k = dust.x;
	float bare = 1.0 - dust.x;
	ALBEDO = mix(ALBEDO, dirt_col * dust.y * mix(0.3, 1.0, open), dust.x);
	METALLIC *= bare;
	ROUGHNESS = mix(ROUGHNESS, 0.95, min(1.0, dust.x * 1.5));   // even a thin film kills the mirror
	SPECULAR *= 0.15 + 0.85 * bare;
	base_k *= bare;
	coat_k *= bare * bare;
	spark *= bare;
	GROUND_REFLECTION(n, ao_v)
	EMISSION += lamp * (1.0 - 0.6 * dust.x);
}

float ggx(float nh, float a) {
	float a2 = a * a;
	float d = (nh * a2 - nh) * nh + 1.0;
	return a2 / (3.14159 * d * d);
}

void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (LIGHT_IS_DIRECTIONAL) {
		// Sun behind the car: a thin bright edge, wider and softer where dust scatters the light.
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
		DIFFUSE_LIGHT += e * (1.0 - base_k * 0.75) / 3.14159;      // metallic paint: deep colour, the light sits in the highlight
		float fv = 0.25 / max(lh * lh, 0.12);
		float base = ggx(nh, rough * rough + 0.06) * fv * base_k * 0.62;
		vec3 s = ALBEDO * base * (1.0 + spark * 1.5);
		float f = 0.045 + 0.955 * pow(1.0 - lh, 5.0);
		s += vec3(min(ggx(clamp(dot(NORMAL, h), 0.0, 1.0), 0.022), 900.0) * fv * f * coat_k);
		SPECULAR_LIGHT += e * s * SPECULAR_AMOUNT;
	}
}
