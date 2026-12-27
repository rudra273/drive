render_mode diffuse_lambert;
// Snow Mountains ground. control_tex: r rock, g dirty compacted snow, b forest (tints the land beyond the drawn trees), a ice.
#define DUST
#include "ow_common.gdshaderinc"
#include "strata.gdshaderinc"
// CDLOD: every patch is the same 8 x 8 grid at some power of two. Heights come from a texture (mip k = level k), vertices morph
// into the next level before it takes over, so there are no cracks and no pops, and level 0 is exactly the collision surface.
uniform highp sampler2D height_tex : filter_nearest_mipmap, repeat_disable;
uniform sampler2D norm_tex : filter_linear_mipmap, repeat_disable;
uniform float lod0 = 110.0;
uniform vec3 cam_lod;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D control_tex : filter_linear, repeat_disable; // rock, gravel, sand, ground cover
uniform sampler2DArray ground : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 base_layers = vec2(0.0, 1.0);
uniform vec3 layers = vec3(2.0, 3.0, 4.0);
#ifdef HOLE
uniform vec4 tube_a[8]; // centre x, z, direction x, z
uniform vec4 tube_b[8]; // half length, half width, floor at the centre, climb per metre
uniform int tubes = 0;
#endif
varying vec3 v_w;
uniform float h0 = 0.0;
float H(ivec2 p, int k) { return h0 + 655.35 * texelFetch(height_tex, clamp(p, ivec2(0), ivec2((1024 >> k) - 1)), k).r; }
void vertex() {
	int k = int(INSTANCE_CUSTOM.x + 0.5); float c = 3.0 * float(1 << k);
	ivec2 g = ivec2(round((MODEL_MATRIX[3].xz + 1536.0) / c)) + ivec2(round(VERTEX.xz));
	vec2 p = vec2(g) * c - 1536.0; float h = H(g, k);
	if (k < 5) {
		float r = lod0 * float(1 << k); float m = clamp((distance(vec3(p.x, 0.0, p.y), cam_lod) / r - 0.85) / 0.14, 0.0, 1.0);
		if (m > 0.0) { ivec2 o = ivec2(g.x & 1, g.y & 1); h = mix(h, 0.5 * (H((g + ivec2(o.x, -o.y)) / 2, k + 1) + H((g + ivec2(-o.x, o.y)) / 2, k + 1)), m); }
	}
	v_w = vec3(p.x, h, p.y);
	VERTEX = vec3(VERTEX.x, h - MODEL_MATRIX[3].y, VERTEX.z);
	NORMAL = vec3(0.0, 1.0, 0.0); TANGENT = vec3(1.0, 0.0, 0.0); BINORMAL = vec3(0.0, 0.0, 1.0);
}
varying float v_sun; varying float v_ice;
const mat2 WIND = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)); // x along the wind
void fragment() {
#ifdef HOLE
	for (int i = 0; i < tubes; i++) {
		vec2 q = v_w.xz - tube_a[i].xy; float al = dot(q, tube_a[i].zw); float la = dot(q, vec2(-tube_a[i].w, tube_a[i].z));
		if (abs(al) < tube_b[i].x && abs(la) < tube_b[i].y && abs(v_w.y - tube_b[i].z - tube_b[i].w * al - 3.4) < 3.46) discard;
	}
#endif
	vec2 muv = map_uv(v_w); vec4 lm = texture(light_map, muv); vec3 col = texture(macro_tex, muv).rgb; vec4 ctl = texture(control_tex, muv);
	float dist = length(v_w - cam_pos); v_sun = sun_of(lm.rgb);
	vec3 nt = texture(norm_tex, muv).xyz * 2.0 - 1.0; vec3 wn = normalize(vec3(nt.x, nt.z, -nt.y));
	vec4 big = texture(noise_tex, v_w.xz * 0.0125); vec4 mid = texture(noise_tex, v_w.xz * 0.071, 0.6);
	vec2 wp = WIND * v_w.xz; vec4 dr = texture(noise_tex, vec2(wp.x * 0.007, wp.y * 0.026), 1.0);
	// --- snow: wind-packed crust, long soft drifts
	float tex = texture(ground, vec3(wp * vec2(0.09, 0.16), 4.0)).g * DET;
	float near = 1.0 - smoothstep(30.0, 160.0, dist);
	col *= mix(0.93, 1.05, dr.g) * mix(0.965, 1.03, big.r) * mix(1.0, tex, 0.10 + 0.16 * near);
	// --- dirty compacted snow beside roads, lumpy
	float dirt = clamp(ctl.g * 1.5 - 0.25 + (mid.g - 0.5) * 0.9 * step(0.02, ctl.g), 0.0, 1.0);
	vec3 gr = texture(ground, vec3(v_w.xz * 0.23, 3.0)).rgb * DET;
	col = mix(col, vec3(0.69, 0.705, 0.73) * mix(vec3(1.0), gr, 0.42 * near + 0.1), dirt * 0.8);
	// --- rock where it is too steep for snow to stay
	vec3 an = abs(wn); float ex = ctl.r + (mid.r - 0.5) * 0.45 * step(0.03, ctl.r);
	float rk = smoothstep(0.22, 0.62, ex) * (1.0 - ctl.a); float nk = 0.0; vec3 dx = dFdx(v_w); vec3 dy = dFdy(v_w); vec2 p = v_w.xz; vec2 gx = dx.xz; vec2 gy = dy.xz;
	if (rk > 0.01) {
		if (an.x > an.z) { p = vec2(v_w.z, -v_w.y); gx = vec2(dx.z, -dx.y); gy = vec2(dy.z, -dy.y); } else { p = vec2(v_w.x, -v_w.y); gx = vec2(dx.x, -dx.y); gy = vec2(dy.x, -dy.y); }
		vec4 o = textureGrad(ground, vec3(p * 0.11, 2.0), gx * 0.11, gy * 0.11); vec4 o2 = textureGrad(ground, vec3(p.yx * vec2(0.021, 0.027), 2.0), gx.yx * 0.024, gy.yx * 0.024);
		float far = smoothstep(120.0, 900.0, dist); float gul = texture(noise_tex, vec2(p.x * 0.013, p.y * 0.0047)).g; // snow keeps to the ledges
		vec3 r = strata(v_w, (big.r - 0.5) * 0.8) * mix(o.rgb * DET, vec3(1.0), smoothstep(80.0, 300.0, dist) * 0.7) * mix(0.62, 1.38, o2.g) * mix(0.85, 1.12, big.g);
		float sn = smoothstep(mix(0.50, 0.40, far), mix(0.66, 0.78, far), gul + (o2.a - 0.5) * 0.35 + (o.a - 0.5) * 0.25 + (0.5 - ctl.r) * 0.35);
		nk = rk * (1.0 - sn); nk = clamp((nk - 0.5) * 2.4 + 0.5 + (0.5 - o.a) * near, 0.0, 1.0) * step(0.04, nk); col = mix(col, r, nk);
	}
	// --- forest in the distance
	float fz = ctl.b * smoothstep(FOREST0, FOREST1, dist); if (fz > 0.0) { float tr = mix(mid.b, big.a, 0.55 + 0.25 * smoothstep(800.0, 1800.0, dist)) * 0.7 + dr.b * 0.3; col = mix(col, mix(vec3(0.27, 0.315, 0.32), vec3(0.60, 0.635, 0.66), smoothstep(0.36, 0.68, tr)), fz * 0.9 * (1.0 - nk)); }
	// --- ice: swept dark patches between wind-blown snow, cracks
	v_ice = 0.0; float rough = 1.0; float spec = 0.0;
	if (ctl.a > 0.02) {
		float ed = clamp(ctl.a * 1.6 - 0.3 + (mid.g - 0.5) * 0.5, 0.0, 1.0); vec4 c1 = texture(noise_tex, v_w.xz * 0.0061, 2.6); vec4 c2 = texture(noise_tex, v_w.zx * 0.019 + 0.3, 2.2);
		float w1 = 0.0022 + dist * 0.00004; float cr = max(smoothstep(w1 * 2.2, w1 * 0.4, abs(c1.r - 0.5)), 0.65 * smoothstep(w1 * 3.0, w1, abs(c2.b - 0.5)) * (1.0 - smoothstep(60.0, 160.0, dist)));
		float blown = smoothstep(0.44, 0.60, dr.g * 0.75 + big.b * 0.25 + (mid.r - 0.5) * 0.16); blown = mix(blown, 0.55 + (big.r - 0.5) * 0.8, smoothstep(250.0, 1000.0, dist) * 0.75);
		vec3 ic = mix(vec3(0.30, 0.42, 0.50), vec3(0.43, 0.555, 0.62), c2.g) * mix(0.9, 1.1, big.g); ic = mix(ic, vec3(0.78, 0.86, 0.90), cr * 0.75 + 0.12 * mid.b);
		v_ice = ed * (1.0 - blown); col = mix(col, mix(ic, col * 0.99, blown), ed); rough = mix(1.0, 0.16, v_ice); spec = 0.5 * v_ice;
	}
	col *= mix(vec3(0.80, 0.915, 1.10), vec3(1.0), clamp(v_sun, 0.0, 1.0)); // blue shade
	vec3 nn = wn;
#ifndef LOW
	float low = pow(clamp(dot((v_w - cam_pos) / max(dist, 0.01), to_sun), 0.0, 1.0), 5.0) * clamp(v_sun, 0.0, 1.0) * (1.0 - sun_sel.w) * (1.0 - nk) * (1.0 - v_ice); // the crust shines towards a low sun
	col += dust_sun * low * (0.05 + 0.16 * smoothstep(0.45, 0.75, mid.g * 0.5 + dr.g * 0.5)) * (1.0 - lamps);
	float nf = (1.0 - nk) * (1.0 - 0.75 * smoothstep(60.0, 420.0, dist)) * (1.0 - v_ice * 0.9);
	vec3 d1 = texture(ground_n, vec3(wp * vec2(0.012, 0.034), 4.0)).xyz * 2.0 - 1.0; vec2 dn = d1.xy * 0.55;
	vec3 d2 = texture(ground_n, vec3(wp * vec2(0.07, 0.15) + 0.4, 4.0)).xyz * 2.0 - 1.0; dn += d2.xy * 0.42 * near;
	vec3 dw = vec3(dn.x * 0.8 + dn.y * 0.6, 0.0, dn.x * 0.6 - dn.y * 0.8); nn = normalize(wn + dw * nf); // back from wind space
#ifdef HIGH
	vec3 rn = textureGrad(ground_n, vec3(p * 0.11, 2.0), gx * 0.11, gy * 0.11).xyz * 2.0 - 1.0; nn = normalize(nn + (an.x > an.z ? vec3(0.0, rn.y, rn.x) : vec3(rn.x, rn.y, 0.0)) * nk * 1.2 * (1.0 - smoothstep(80.0, 260.0, dist)));
	if (dist < 34.0) { vec2 g = floor(v_w.xz * 70.0); float tw = hash12(g + floor(dot(VIEW, vec3(1.0)) * 6.0)); col += step(0.9975 - 0.006 * low, tw) * (0.5 + 0.5 * low) * clamp(dot(lm.rgb, sun_sel.xyz), 0.0, 1.0) * (1.0 - sun_sel.w) * (1.0 - nk) * (1.0 - dist / 34.0); } // sparkle
#endif
#endif
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ALBEDO = col; AO = lm.a; ROUGHNESS = rough; SPECULAR = spec; FOG = dust_fog(v_w);
	if (lamps > 0.0) EMISSION = col * texture(pool_map, muv).rgb * lamps;
}
void light() {
	vec3 rad = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0) * LIGHT_COLOR / PI; DIFFUSE_LIGHT += LAM(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * rad;
	if (v_ice > 0.02) SPECULAR_LIGHT += rad * v_ice * pow(clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0), 180.0) * 1.6;
}
