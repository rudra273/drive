render_mode diffuse_lambert;
// Roads and junctions. UV: signed metres from the centre line, metres along the road. UV2: half width, class index + stop-line flags (.25 start, .5 end).
// COLOR r: distance to the junction mouth (0 .. .5 from the start, 1 .. .5 from the end, 24 m), g: 1 inside a junction, b: solid centre line / junction edge line, a: dust, 1 = indoors.
#include "ow_common.gdshaderinc"
uniform sampler2D asphalt : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2DArray ground : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 cls_a[8]; // centre style (0 none 1 white dashes 2 yellow 3 double yellow), edge line, lanes per side, look (0 asphalt 1 dirt 2 cobble)
uniform vec4 cls_b[8]; // pavement width, zebra crossings, asphalt brightness, dust on the edges
uniform vec3 verge_col = vec3(0.41, 0.385, 0.34);
uniform vec3 dirt_col = vec3(0.60, 0.46, 0.34);
uniform vec3 white_col = vec3(0.80, 0.80, 0.775);
uniform vec3 yellow_col = vec3(0.80, 0.58, 0.14);
uniform float wet = 0.0; // night: long streaks of the baked lamp pools, Medium and High
varying vec3 v_w; varying float v_sun; varying vec3 v_n;
void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; v_n = NORMAL;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0); // pulled towards the eye along the view ray: same pixel, never under coarse terrain
	POSITION = PROJECTION_MATRIX * vec4(v.xyz * (1.0 - min(length(v.xyz) * 0.00002, 0.012)), 1.0);
}
float stripe(float d, float h, float fw) { return clamp((h - abs(d)) / fw + 0.5, 0.0, 1.0) * min(1.0, 2.0 * h / fw); }
float band(float x, float a, float b, float fw) { return clamp((x - a) / fw + 0.5, 0.0, 1.0) * clamp((b - x) / fw + 0.5, 0.0, 1.0) * min(1.0, (b - a) / fw); }
void fragment() {
	float lat = UV.x; float s = UV.y; float hw = UV2.x; int ci = int(floor(UV2.y + 0.01)); float fl4 = floor(fract(UV2.y + 0.01) * 4.0);
	vec4 A = cls_a[ci]; vec4 B = cls_b[ci]; float al = abs(lat);
	vec4 lm = texture(light_map, map_uv(v_w)); float dist = length(v_w - cam_pos);
	float indoor = smoothstep(0.75, 0.95, COLOR.a); float dust = min(COLOR.a, 0.5) * 2.0 * (1.0 - indoor); float junc = COLOR.g;
	v_sun = sun_of(lm.rgb) * (1.0 - indoor);
	vec4 nz = texture(noise_tex, v_w.xz * 0.0091); vec4 nf = texture(noise_tex, v_w.xz * 0.095); vec4 nm = texture(noise_tex, v_w.zx * 0.031);
	float fl = fwidth(lat) + 0.004; float fs = fwidth(s) + 0.004;
	vec3 col; float rough; float nk = 0.0; vec3 wn = normalize(v_n); float paint = 0.0;
	vec3 mac = texture(macro_tex, map_uv(v_w)).rgb;
	vec3 gr = texture(ground, vec3(v_w.xz * 0.37, 3.0)).rgb * DET; vec3 gfar = mix(gr, vec3(1.0), smoothstep(40.0, 150.0, dist) * 0.8);
	if (A.w > 0.5 && A.w < 1.5) { // dirt: two packed wheel tracks, loose stones between, ragged edge
		float w = al + (nm.g - 0.5) * 1.5 + (nf.g - 0.5) * 0.7;
		vec3 dc = dirt_col;
#ifdef FOREST
		float kind = fract(A.w + 0.01); float mud = step(0.3, kind); // look 1.2 = grey gravel, 1.4 = wet mud
		dc = mix(dc, vec3(dot(dc, vec3(0.333))), 0.45) * vec3(0.98, 0.92, 0.84); // forest soil: brown, not red
		dc = mix(mix(dc, vec3(0.50, 0.475, 0.42), step(0.1, kind) * (1.0 - mud)), dc * vec3(0.66, 0.62, 0.58), mud);
#endif
		float tr = exp(-pow((al - 1.15 - (nz.r - 0.5) * 0.5) / 0.55, 2.0)) * (1.0 - junc) + junc * 0.6;
		col = mix(dc * mix(0.80, 0.98, nm.r), dc * 1.12, tr) * mix(gfar, vec3(1.0), tr * 0.55) * mix(0.92, 1.08, nf.b);
		float out_ = max(smoothstep(hw - 1.1, hw + 0.4, w), dust);
		col = mix(col, mac * mix(0.92, 1.06, nf.r) * gfar, out_);
		rough = 1.0;
#ifdef FOREST
		float pud = mud * smoothstep(0.52, 0.60, nm.b * 0.55 + nf.a * 0.45 + tr * 0.10) * (1.0 - out_); col *= 1.0 - 0.34 * pud; rough = mix(rough, 0.30, pud);
#endif
	} else {
		vec4 a = texture(asphalt, v_w.xz * 0.25);
#ifndef LOW
		a = mix(a, texture(asphalt, v_w.zx * vec2(-0.19, 0.177) + vec2(0.37, 0.11)), smoothstep(0.40, 0.60, nz.g + (nf.b - 0.5) * 0.25));
#endif
		float crk = smoothstep(0.74, 0.90, texture(noise_tex, v_w.xz * 0.013 + 0.4).a);
		a.rgb = mix(max(a.rgb, vec3(0.33) + a.rgb * 0.14), a.rgb, crk);
		col = a.rgb * vec3(0.70, 0.705, 0.72) * B.z; rough = clamp(a.a * 0.35 + 0.55, 0.0, 1.0); nk = mix(0.45, 0.8, crk);
		float cell = floor(s / 46.0); float hp = hash12(vec2(cell, hw * 7.0)); float tone = mix(mix(0.92, 1.08, hp), 1.0, junc);
		vec2 pc = vec2(floor((lat + hw) / (hw * 0.5)), floor(s / 7.0)); float ph = hash12(pc + 3.7); float pfx = fract((lat + hw) / (hw * 0.5)) * hw * 0.5; float pfy = fract(s / 7.0) * 7.0;
		float pm = step(ph, 0.05) * step(al, hw - 0.5) * (1.0 - junc); float pe = min(min(pfx, hw * 0.5 - pfx), min(pfy, 7.0 - pfy)) - 0.18 - nf.g * 0.10; float fwp = max(fs, fl) + 0.01;
		float inp = pm * clamp(pe / fwp + 0.5, 0.0, 1.0); tone = mix(tone, 0.80 + ph * 2.0, inp); float seal = max(pm * stripe(pe, 0.035, fwp), 0.7 * stripe(fract(s / 46.0) * 46.0 - 0.3, 0.03, fwp) * (1.0 - junc));
		col *= tone * mix(0.90, 1.10, nz.r) * mix(0.95, 1.05, nf.r) * (1.0 - 0.38 * seal);
		// tyre-worn wheel paths in every lane
		float lw = (hw - 0.45) / A.z; float lx = abs(fract((al + 1e-3) / lw) * lw - lw * 0.5); float wp = exp(-pow((lx - 0.78) / 0.34, 2.0));
		col *= 1.0 - mix(0.13 * wp * mix(0.5, 1.0, nz.b), 0.05, junc); rough -= 0.07 * wp * (1.0 - junc);
		// paint
		float wear = smoothstep(0.16, 0.40, nf.b * 0.6 + a.g * 0.55 + 0.10);
		float edge = A.y * stripe(al - (hw - 0.42), 0.075, fl) * mix(1.0, step(0.5, COLOR.b), junc);
		float md = (COLOR.r < 0.5 ? COLOR.r : 1.0 - COLOR.r) * 48.0; float solid = max(COLOR.b * (1.0 - junc), step(md, 23.5) * smoothstep(18.0, 16.0, md));
		float dash = clamp((1.5 - abs(mod(s, 9.0) - 4.5)) / fs + 0.5, 0.0, 1.0); float zeb = B.y * step(md, 5.6);
		float cl = 0.0; vec3 cc = white_col;
		if (A.x > 2.5) { cl = stripe(al - 0.14, 0.055, fl); cc = yellow_col; }
		else if (A.x > 0.5) { cl = mix(stripe(lat, 0.06, fl) * dash, A.x > 1.5 ? stripe(al - 0.13, 0.055, fl) : stripe(lat, 0.06, fl), solid); cc = A.x > 1.5 ? yellow_col : white_col; }
		if (A.z > 1.5) edge = max(edge, stripe(al - lw, 0.06, fl) * dash * step(6.0, md));
		cl *= (1.0 - junc) * (1.0 - zeb); edge *= 1.0 - zeb;
		// stop line on the approach lane, zebra crossing in towns
		bool at_b = COLOR.r >= 0.5; bool has = at_b ? fl4 >= 2.0 : mod(fl4, 2.0) >= 1.0; float side = at_b ? lat : -lat; float s0 = B.y > 0.5 ? 5.6 : 0.7;
		float stopl = has ? band(md, s0, s0 + 0.42, fs) * band(side, 0.25, hw - 0.5, fl) * (1.0 - junc) : 0.0;
		float zb = B.y * band(md, 1.6, 4.6, fs) * step(al, hw - 0.35) * clamp((0.27 - abs(fract(lat / 1.1) * 1.1 - 0.55)) / fl + 0.5, 0.0, 1.0) * (1.0 - junc);
		col = mix(col, white_col, max(max(edge, stopl), zb) * wear * 0.92); col = mix(col, cc, cl * wear * 0.92); paint = max(max(edge, cl), max(stopl, zb)) * wear;
		rough = mix(rough - 0.1 * inp, 0.55, paint);
		float dk = B.w * smoothstep(hw - 1.3, hw + 0.1, al + (nm.g - 0.5) * 1.4) * 0.75; col = mix(col, mac * gfar, max(dk, dust * smoothstep(0.75, 0.25, nm.g)));
		if (al > hw) {
			float x = al - hw;
			if (B.x > 0.0) { // kerb stone, then paving slabs
				vec4 cs = texture(ground, vec3(v_w.xz * 0.33, 6.0)); vec2 sl = fract(vec2(x, s) / 0.62); vec2 g2 = min(sl, 1.0 - sl) * 0.62; float jt = junc > 0.5 ? 0.0 : clamp(1.0 - min(g2.x, g2.y) / (0.012 + fl), 0.0, 1.0) * clamp(1.0 - fl * 4.0, 0.0, 1.0);
				float kb = step(x, 0.34); col = cs.rgb * DET * mix(vec3(0.50, 0.49, 0.475) * mix(0.9, 1.08, nm.r), vec3(0.62, 0.615, 0.60), kb) * (1.0 - 0.3 * jt * (1.0 - kb)); col *= x < 0.17 ? 0.80 : 1.0; rough = 0.8; nk = 0.0;
			} else { float t = smoothstep(0.0, 0.5, x + (nf.g - 0.5) * 0.8); if (A.w < 0.5 || A.w > 1.5) col = mix(col, verge_col * gfar * mix(0.85, 1.1, nm.r), t); col = mix(col, mac * gfar, smoothstep(0.9, 2.2, x + (nm.g - 0.5) * 1.6)); rough = mix(rough, 1.0, t); nk *= 1.0 - t; }
		}
	}
#ifdef DUST
#ifdef KERBED
	if (A.w < 0.5 && B.x <= 0.0) // streets with a pavement stay clean
#else
	if (A.w < 0.5)
#endif
	{ // sand blown over the edge in tongues, thin veils in the lane, an old wheel track on the shoulder
		float tongue = al + (nz.r - 0.62) * 3.6 + (nm.r - 0.5) * 1.1 + (nf.g - 0.5) * 0.45; float drift = smoothstep(hw - 0.55, hw + 0.6, tongue) * (1.0 - indoor);
		float veil = smoothstep(0.50, 0.78, nm.r * 0.55 + nz.a * 0.45 + (nf.r - 0.5) * 0.2) * 0.20 * (1.0 - indoor);
		
#ifdef LOW
		vec3 sd = mac * gfar;
#else
		vec3 sd = mac * gfar * mix(0.83, 1.15, texture(noise_tex, v_w.xz * 0.0125).g); // the same slow tones as the ground beside it
#endif
		 float tk = exp(-pow((al - hw - 1.15) / 0.16, 2.0)) * smoothstep(0.35, 0.6, nz.g) * step(hw, al); sd *= 1.0 - 0.20 * tk;
		float sm = max(drift * mix(0.80, 1.0, nf.b), veil); col = mix(col, sd, sm); rough = mix(rough, 1.0, sm); nk *= 1.0 - sm;
	}
	FOG = dust_fog(v_w);
#endif
	ALBEDO = col; ROUGHNESS = clamp(rough, 0.35, 1.0); SPECULAR = 0.5; METALLIC = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
#ifdef HIGH
	if (nk > 0.0) { vec3 dn = texture(asphalt_n, v_w.xz * 0.25).xyz * 2.0 - 1.0; NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn + vec3(dn.x, 0.0, -dn.y) * nk * (1.0 - smoothstep(10.0, 45.0, dist)) * (1.0 - 0.6 * paint)), 0.0)).xyz); }
#endif
	EMISSION = col * vec3(1.0, 0.86, 0.62) * indoor * 0.95 * (0.55 + 0.45 * cos(s * TAU / 16.0));
	if (lamps > 0.0) {
		EMISSION += col * texture(pool_map, map_uv(v_w)).rgb * lamps * (1.0 - indoor);
#ifndef LOW
		if (wet > 0.0) { // one read of the pool map where the mirrored ray reaches lamp height
			vec3 vd = normalize(v_w - cam_pos); vec3 rn = normalize(vec3((nf.r - 0.5) * 0.10, 1.0, (nm.b - 0.5) * 0.10)); vec3 rd = reflect(vd, rn);
			vec3 pl = textureLod(pool_map, map_uv(v_w + rd * (9.0 / max(rd.y, 0.06))), 0.0).rgb; float fr = 0.04 + 0.96 * pow(1.0 - clamp(-dot(vd, rn), 0.0, 1.0), 5.0);
			EMISSION += pl * pl * fr * wet * lamps * mix(1.0, 0.35, step(hw, al)) * (1.0 - indoor);
		}
#endif
	}
	AO = mix(lm.a, 0.35, indoor);
}
void light() {
#ifdef DUST
	float dry = smoothstep(0.85, 1.0, ROUGHNESS); // loose sand: lit like the ground beside it, no glare
	float nl = mix(0.8, 1.0, dry) * sqrt(clamp(dot(NORMAL, LIGHT), 0.0, 1.0));
#else
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
#endif
	vec3 rad = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0) * LIGHT_COLOR * nl; DIFFUSE_LIGHT += rad / PI;
	vec3 h = normalize(VIEW + LIGHT); float nh = clamp(dot(NORMAL, h), 0.0, 1.0); float lh = clamp(dot(LIGHT, h), 0.0, 1.0); float r2 = ROUGHNESS * ROUGHNESS; float a2 = r2 * r2; float d = nh * nh * (a2 - 1.0) + 1.00001;
	SPECULAR_LIGHT += rad / PI * min(a2 / (d * d * max(0.1, lh * lh) * (r2 * 4.0 + 2.0)), 9.0) * (0.035 + 0.965 * pow(1.0 - lh, 5.0))
#ifdef DUST
		* (1.0 - dry)
#endif
		;
}
