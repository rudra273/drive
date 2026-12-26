// Every solid part of the bike in one material, so that body, fork and swingarm cost one draw each. UV.x picks the palette entry
// (P in bike/src/make_bike.py); entries 0 and 1 are lacquered paint with the side graphics, 15..18 are lamps. FULL = medium and high.
// Sun and lamps are added in light(): a metallic base coat under a mirror-sharp lacquer for paint, plain GGX for the rest.
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
uniform vec4 pal[24];                                    // rgb linear, roughness
uniform float pal_m[24];
uniform vec3 base_color : source_color = vec3(0.45, 0.01, 0.015);
uniform vec3 flop_color : source_color = vec3(0.2, 0.0, 0.01);
uniform vec3 accent_color : source_color = vec3(0.02);
uniform vec3 light_color : source_color = vec3(0.8);
uniform float metal = 0.55;
uniform float rough = 0.38;
uniform float coat = 1.0;
uniform float flake = 0.6;
uniform sampler2D livery : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float livery_on = 1.0;
uniform vec3 origin = vec3(0.0);                         // where this node's zero lies on the bike
uniform vec3 slide = vec3(0.0);                          // suspension travel of the parts marked in COLOR.b
uniform float head = 0.0;
uniform float tail = 0.0;
uniform float brake = 0.0;
uniform float turn_l = 0.0;
uniform float turn_r = 0.0;
varying vec3 opos;
varying vec3 onrm;
varying flat vec4 pv;
varying flat vec2 pm;
varying float ao_v;
varying float aux;
varying float lie;
varying float coat_k;
varying float base_k;
varying vec3 flake_n;

void vertex() {
	int i = clamp(int(UV.x), 0, 23);
	pv = pal[i];
	pm = vec2(pal_m[i], float(i));
	aux = UV.y;
	opos = VERTEX + origin;
	onrm = NORMAL;
	ao_v = COLOR.r;
	lie = dirt_lie(opos, NORMAL);
	VERTEX += slide * COLOR.b;
}

float hash31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float nv = clamp(dot(n, VIEW), 0.0, 1.0);
	float id = pm.y;
	float px = max(length(dFdx(opos)), length(dFdy(opos)));
	float open = smoothstep(0.02, 0.55, ao_v);
	vec3 col = pv.rgb;
	float r = pv.a;
	float m = pm.x;
	float spec = 0.5;
	vec3 lamp = vec3(0.0);
	float wipe = 1.0;
	flake_n = n;
	coat_k = 0.0;
	base_k = 0.0;
	if (id < 1.5) {
		vec3 paint = mix(flop_color, base_color, smoothstep(0.05, 0.8, nv));
		vec3 second = accent_color;
		float cut = 1.0;
		if (id > 0.5) paint = second;
		else if (livery_on > 0.5) {
			vec2 uv = vec2((opos.z + 0.90) / 1.8, clamp((1.05 - opos.y) / 0.9, 0.002, 0.998) * 0.5 + (opos.x > 0.0 ? 0.5 : 0.0));
			vec3 t = texture(livery, uv).rgb;
			float side = smoothstep(0.10, 0.45, abs(onrm.x));            // no smeared graphics where the panel faces up or forward
			paint = mix(paint, second, t.r * side);
			paint = mix(paint, light_color, t.g * side);
			cut = mix(1.0, t.b, side);
		}
#ifdef FULL
		float fade = flake * (1.0 - smoothstep(0.0003, 0.0011, px));
		if (fade > 0.01) {
			vec3 cell = floor(opos * 1100.0);
			float h1 = hash31(cell);
			float h2 = hash31(cell + 17.0);
			flake_n = normalize(n + vec3(h1 - 0.5, h2 - 0.5, fract(h1 * 7.0 + h2) - 0.5) * 0.30 * fade);
			paint *= 1.0 + (h2 - 0.45) * 0.25 * fade;
		}
#endif
		col = paint * mix(0.03, 1.0, open) * cut;
		m = metal * 0.16 * coat * open;
		r = mix(rough, 0.04, coat);
		spec = mix(0.4, 0.7, coat) * open * cut;
		base_k = metal * open;
		coat_k = coat * open * cut;
	} else if (id > 14.5 && id < 18.5) {
		wipe = 0.4;
		float face = 0.5 + 0.5 * nv;
		if (id < 15.5) {                                      // projector lenses
			float d = length(vec2(aux - 0.5, 0.0)) * 2.0;
			lamp = vec3(0.90, 0.95, 1.0) * (0.05 + head * 5.0 * (1.1 - 0.5 * d)) * face;
			col = vec3(0.05, 0.06, 0.075) * (1.3 - d);
			r = 0.05;
		} else if (id < 16.5) lamp = vec3(0.86, 0.93, 1.0) * (2.6 + head * 1.6) * face;
		else if (id < 17.5) {
			float seg = 0.7 + 0.3 * smoothstep(0.12, 0.22, abs(fract(opos.x * 90.0) - 0.5)) * (1.0 - smoothstep(0.002, 0.006, px));
			lamp = vec3(1.0, 0.012, 0.008) * (0.30 + tail * 0.55 + brake * 2.4) * seg * face;
		} else lamp = vec3(1.0, 0.30, 0.01) * 2.6 * (opos.x > 0.0 ? turn_r : turn_l) * face;
	} else if (id > 20.5 && id < 21.5) {                      // chain: links along its length
		float f = abs(fract(aux * 6.0) - 0.5);
		float w = 1.0 - smoothstep(0.002, 0.008, px);
		col *= mix(0.6, 0.25 + 1.1 * smoothstep(0.12, 0.2, f), w);
	} else if (id > 21.5 && id < 22.5) {                      // radiator core
		vec2 q = abs(fract(opos.xy * vec2(260.0, 90.0)) - 0.5);
		col *= mix(0.55, 0.15 + 1.6 * smoothstep(0.30, 0.42, max(q.x * 0.8, q.y)), 1.0 - smoothstep(0.001, 0.004, px));
	} else if (id > 22.5) {                                   // carbon twill
		vec3 a = abs(onrm);
		vec2 p = (a.x > a.y && a.x > a.z ? opos.zy : (a.y > a.z ? opos.xz : opos.xy)) * 150.0;
		p = vec2(p.x + p.y, p.x - p.y) * 0.7071;
		col *= mix(1.0, step(2.0, mod(floor(p.x) + floor(p.y), 4.0)) > 0.5 ? 1.4 : 0.6, 1.0 - smoothstep(0.001, 0.005, px));
		coat_k = 0.35 * open;
	} else if (id > 9.5 && id < 10.5) {                       // seat cover: stitched ribs and grain
		float w = 1.0 - smoothstep(0.0015, 0.006, px);
		float rib = abs(fract(opos.z * 34.0) - 0.5);
		col *= 1.0 - 0.45 * smoothstep(0.42, 0.48, rib) * step(0.80, onrm.y) * w;
	}
	if (id > 1.5) spec *= mix(0.1, 1.0, open);
	ALBEDO = col;
	METALLIC = m;
	ROUGHNESS = aa_rough(r, n);
	SPECULAR = spec;
	AO = ao_v;
	AO_LIGHT_AFFECT = 0.40;
	EMISSION = vec3(0.0);
	vec2 dust = dirt_cover(lie, opos, 0.0) * vec2(wipe, 1.0);
	float bare = 1.0 - dust.x;
	ALBEDO = mix(ALBEDO, dirt_col * dust.y * mix(0.3, 1.0, open), dust.x);
	METALLIC *= bare;
	ROUGHNESS = mix(ROUGHNESS, 0.95, min(1.0, dust.x * 1.5));
	SPECULAR *= 0.15 + 0.85 * bare;
	base_k *= bare;
	coat_k *= bare * bare;
	GROUND_REFLECTION(n, ao_v)
	EMISSION += lamp * (1.0 - 0.6 * dust.x);
}

float ggx(float nh, float a) {
	float a2 = a * a;
	float d = (nh * a2 - nh) * nh + 1.0;
	return a2 / (3.14159 * d * d);
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {                               // sun from behind: a thin bright edge
		float back = max(-dot(VIEW, LIGHT), 0.0);
		float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		edge *= edge * edge;
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * back * back * edge * smoothstep(-0.30, 0.30, dot(NORMAL, LIGHT)) * 0.05;
	}
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	if (nl > 0.0) {
		vec3 h = normalize(VIEW + LIGHT);
		float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
		float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
		vec3 e = LIGHT_COLOR * ATTENUATION * nl;
		float fv = 0.25 / max(lh * lh, 0.12);
		float f = pow(1.0 - lh, 5.0);
		DIFFUSE_LIGHT += e * (1.0 - base_k * 0.45) / 3.14159;
		vec3 s = ALBEDO * ggx(clamp(dot(flake_n, h), 0.0, 1.0), rough * rough + 0.10) * fv * base_k;
		vec3 f0 = mix(vec3(0.08 * SPECULAR_AMOUNT), ALBEDO, METALLIC);
		float plain = 1.0 - min(1.0, base_k * 4.0 + coat_k);
		s += (f0 + (vec3(1.0) - f0) * f) * min(ggx(nh, max(ROUGHNESS * ROUGHNESS, 0.004)), 200.0) * fv * plain;
		s += vec3(min(ggx(nh, 0.022), 900.0) * fv * (0.045 + 0.955 * f) * coat_k);
		SPECULAR_LIGHT += e * s;
	}
}
