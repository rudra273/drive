render_mode diffuse_lambert;
#include "common.gdshaderinc"
uniform sampler2D asphalt : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float track_len = 7013.0;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
varying vec3 v_w;
varying float v_sun;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; TANGENT = normalize(cross(vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0))); }
float stripe(float d, float h, float fw) { return clamp((h - abs(d)) / fw + 0.5, 0.0, 1.0) * min(1.0, 2.0 * h / fw); }
void fragment() {
	float lat = UV.x; float s = UV.y; float hw = UV2.x;
	vec3 sh = texture(shadow_map, map_uv(v_w)).rgb;
	float dist = length(v_w - cam_pos);
	float indoor = COLOR.r;
	v_sun = mix(baked_sun(sh, dist), 1.0, COLOR.a) * (1.0 - indoor);
	vec4 nz = texture(noise_tex, vec2(lat * 0.021, s * 0.0083));
	vec4 nf = texture(noise_tex, vec2(lat, s) * 0.095);
	vec4 a = texture(asphalt, vec2(lat, s) * 0.25);
#ifndef LOW
	vec4 b = texture(asphalt, vec2(-lat, s * 0.93) * 0.19 + vec2(0.37, 0.11));
	a = mix(a, b, smoothstep(0.40, 0.60, nz.g + (nf.b - 0.5) * 0.25));
#endif
	// the scan has strong cracks: keep them only in worn stretches
	float crk = smoothstep(0.80, 0.93, texture(noise_tex, vec2(lat * 0.03 + 0.4, s * 0.0121)).a);
	a.rgb = mix(max(a.rgb, vec3(0.33) + a.rgb * 0.14), a.rgb, crk);
	vec3 col = a.rgb * vec3(0.70, 0.705, 0.72);
	float rough = clamp(a.a * 0.35 + 0.55, 0.0, 1.0);
	// resurfaced panels and patches with sealed joints
	float cell = floor(s / 46.0); float hp = hash12(vec2(cell, 7.0));
	float tone = mix(0.92, 1.08, hp);
	vec2 pc = vec2(floor((lat + hw) / (hw * 0.5)), floor(s / 7.0)); vec2 pf = vec2(fract((lat + hw) / (hw * 0.5)) * hw * 0.5, fract(s / 7.0) * 7.0);
	float ph = hash12(pc + 3.7);
	float pm = step(ph, 0.055) * step(abs(lat), hw - 0.5);
	float pe = min(min(pf.x, hw * 0.5 - pf.x), min(pf.y, 7.0 - pf.y)) - 0.18 - nf.g * 0.10;
	float fwp = max(fwidth(s), fwidth(lat)) + 0.01;
	float inp = pm * clamp(pe / fwp + 0.5, 0.0, 1.0);
	float seal = pm * stripe(pe, 0.035, fwp);
	tone = mix(tone, 0.80 + ph * 2.0, inp);
	float js = fract(s / 46.0) * 46.0 - 0.3; seal = max(seal, 0.7 * stripe(js, 0.03, fwp));
	col *= tone * mix(0.90, 1.10, nz.r) * mix(0.95, 1.05, nf.r);
	col *= 1.0 - 0.38 * seal;
	// rubbered racing line, stronger under braking; oil streak in the lane centres
	float ln = (COLOR.g * 2.0 - 1.0) * hw;
	float rl = exp(-pow((lat - ln) / (hw * 0.30), 2.0)) * mix(0.55, 1.0, nz.b);
	float tr = 0.6 + 0.4 * (exp(-pow((abs(lat - ln) - 0.8) / 0.34, 2.0)));
	col *= 1.0 - (0.17 + 0.17 * COLOR.b) * rl * tr;
	rough -= 0.10 * rl + 0.10 * inp;
	col *= mix(1.0, 0.88 + 0.2 * nf.g, smoothstep(hw - 1.0, hw, abs(lat)));  // dusty edge
	col = mix(col, vec3(0.41, 0.385, 0.34), smoothstep(hw - 0.55, hw + 0.05, abs(lat) + nf.g * 0.5 - 0.25) * 0.55);
	// paint
	float fl = fwidth(lat) + 0.004; float fs = fwidth(s) + 0.004;
	float wear = smoothstep(0.16, 0.40, nf.b * 0.6 + a.g * 0.55 + 0.10);
	float edge = stripe(abs(lat) - (hw - 0.42), 0.075, fl);
	float corner = smoothstep(0.004, 0.0065, UV2.y);
	float dash = clamp((1.5 - abs(mod(s, 9.0) - 4.5)) / fs + 0.5, 0.0, 1.0);
	float cl = mix(stripe(lat, 0.06, fl) * dash, stripe(abs(lat) - 0.13, 0.055, fl), corner);
	float race = step(6.3, hw);
	vec3 pc_w = vec3(0.80, 0.80, 0.775);
	vec3 pc_y = vec3(0.80, 0.58, 0.14);
	col = mix(col, pc_w, edge * wear * 0.92);
	col = mix(col, mix(pc_y, pc_w, race), cl * wear * 0.92);
	float pnt = max(edge, cl) * wear;
	if (race > 0.5) {   // start line and grid boxes
		float q = s > track_len * 0.5 ? s - track_len : s;
		if (q > -0.1 && q < 1.7) {
			float inl = clamp((0.8 - abs(q - 0.8)) / fs + 0.5, 0.0, 1.0) * step(abs(lat), hw - 0.6);
			float ck = mod(floor(q / 0.533) + floor((lat + 20.0) / 0.533), 2.0);
			col = mix(col, mix(vec3(0.10), pc_w, ck), inl * 0.93); pnt = max(pnt, inl);
		}
		if (q < -5.0 && q > -90.0) {
			float g = mod(-q - 6.0, 16.0); float side = mod(floor((-q - 6.0) / 8.0), 2.0) < 0.5 ? -1.0 : 1.0; g = mod(-q - 6.0, 8.0);
			float x = lat * side - 3.2;
			float bx = stripe(g - 0.2, 0.07, fs) * step(abs(x), 1.25) + stripe(abs(x) - 1.25, 0.07, fl) * step(g, 1.6) * step(0.13, g);
			col = mix(col, pc_w, clamp(bx, 0.0, 1.0) * wear * 0.9);
		}
	}
	rough = mix(rough, 0.55, pnt);
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.35, 1.0);
	SPECULAR = 0.5;
	METALLIC = 0.0;
	FOG = air_fog(v_w, CAMERA_POSITION_WORLD);
#ifdef HIGH
	TANGENT = normalize(dFdx(VERTEX) * dFdy(UV.y) - dFdy(VERTEX) * dFdx(UV.y)); TANGENT *= sign(dot(TANGENT, dFdx(VERTEX) * dFdx(UV.x) + dFdy(VERTEX) * dFdy(UV.x)) + 1e-9);
	BINORMAL = normalize(cross(NORMAL, TANGENT));
	NORMAL_MAP = texture(asphalt_n, vec2(lat, s) * 0.25).xyz;
	NORMAL_MAP_DEPTH = mix(0.45, 0.8, crk) * (1.0 - smoothstep(10.0, 45.0, dist)) * (1.0 - 0.6 * pnt);
#endif
	float pool = 0.55 + 0.45 * cos((s - 1.0) * TAU / 16.0);
	EMISSION = col * vec3(1.0, 0.86, 0.62) * indoor * 0.95 * pool;
	AO = mix(mix(sqrt(sh.b), 1.0, COLOR.a), 0.35, indoor);
}
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 rad = ATTENUATION * v_sun * LIGHT_COLOR * nl;
	DIFFUSE_LIGHT += rad / PI * (lam(nl) / max(nl, 0.001));
	vec3 h = normalize(VIEW + LIGHT);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0); float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	float r2 = ROUGHNESS * ROUGHNESS; float a2 = r2 * r2; float d = nh * nh * (a2 - 1.0) + 1.00001;
	float f = 0.035 + 0.965 * pow(1.0 - lh, 5.0);
	SPECULAR_LIGHT += rad / PI * min(a2 / (d * d * max(0.1, lh * lh) * (r2 * 4.0 + 2.0)), 9.0) * f;
}
