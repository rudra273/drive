render_mode specular_disabled;
#include "ow_common.gdshaderinc"
#include "strata.gdshaderinc"
// Hill Town: terrain.gdshaderinc with tea rows along the contours (control b) and paving (control r and g together). The rows match the bushes of worlds/build/hills.py.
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
varying float v_sun;
void fragment() {
#ifdef HOLE
	for (int i = 0; i < tubes; i++) {
		vec2 q = v_w.xz - tube_a[i].xy; float al = dot(q, tube_a[i].zw); float la = dot(q, vec2(-tube_a[i].w, tube_a[i].z));
		if (abs(al) < tube_b[i].x && abs(la) < tube_b[i].y && abs(v_w.y - tube_b[i].z - tube_b[i].w * al - 3.4) < 3.46) discard;
	}
#endif
	vec2 muv = map_uv(v_w); vec4 lm = texture(light_map, muv); vec3 col = texture(macro_tex, muv).rgb; vec4 ctl = texture(control_tex, muv);
	float dist = length(v_w - cam_pos); v_sun = sun_at(lm.rgb, v_w); if (fleck.z > 0.0) v_sun = flecks(v_sun, sun_of(lm.rgb), v_w, texture(noise_tex, fleck_uv(v_w), 2.5).g);
	vec3 nt = texture(norm_tex, muv).xyz * 2.0 - 1.0; vec3 wn = normalize(vec3(nt.x, nt.z, -nt.y));
	vec4 big = texture(noise_tex, v_w.xz * 0.0125); vec4 mid = texture(noise_tex, v_w.xz * 0.071);
	float n = (mid.g - 0.5) * 0.7;
	float rock = clamp(ctl.r * 1.6 - 0.3 + n * step(0.02, ctl.r), 0.0, 1.0); float grav = clamp(ctl.g + n * step(0.02, ctl.g), 0.0, 1.0); float sand = ctl.b;
	float pave = smoothstep(0.35, 0.65, min(ctl.r, ctl.g)); float tea = sand * (1.0 - pave) * (1.0 - rock); rock *= 1.0 - pave;
	float ov = rock; float id = layers.x; float sc = 0.15;
	if (grav > ov) { ov = grav; id = layers.y; sc = 0.37; }
	if (pave > 0.5) { ov = 1.0; id = 5.0; sc = 0.42; }
	vec3 dx = dFdx(v_w); vec3 dy = dFdy(v_w); vec2 p = v_w.xz; vec2 gx = dx.xz; vec2 gy = dy.xz; vec3 an = abs(wn);
	if (id == layers.x) {
		col = mix(col, strata(v_w, (big.r - 0.5) * 0.8) * tint_rock * 1.0, rock * smoothstep(0.95, 0.75, an.y) * 0.8);
		if (an.y < 0.74) {
			if (an.x > an.z) { p = vec2(v_w.z, -v_w.y); gx = vec2(dx.z, -dx.y); gy = vec2(dy.z, -dy.y); }
			else { p = vec2(v_w.x, -v_w.y); gx = vec2(dx.x, -dx.y); gy = vec2(dy.x, -dy.y); }
		}
	}
	vec4 o = textureGrad(ground, vec3(p * sc, id), gx * sc, gy * sc);
	vec4 a = texture(ground, vec3(v_w.xz * 0.21, base_layers.x));
#ifndef LOW
	vec4 b = texture(ground, vec3(v_w.zx * 0.13 + 0.37, base_layers.y));
	a = mix(a, b, smoothstep(0.35, 0.65, big.b + (b.a - a.a) * 0.6));
	float k2 = sc * 0.27; o = mix(o, textureGrad(ground, vec3(p.yx * k2 + 0.37, id), gx.yx * k2, gy.yx * k2), 0.42);
#endif
	float t = clamp((ov - 0.5) * 2.2 + 0.5 + (o.a - a.a) * 1.6, 0.0, 1.0) * step(0.03, ov);
	vec3 det = mix(a.rgb, o.rgb, t) * DET;
	// fine tiles fade out before they can shimmer; slow irregular tones take over
	col *= mix(det, vec3(1.0), max(0.08, smoothstep(45.0, 190.0, dist) * (1.0 - 0.55 * t)));
	col *= mix(0.83, 1.15, big.g) * mix(0.90, 1.10, mid.g) * mix(0.93, 1.07, texture(noise_tex, v_w.zx * 0.0023).r);
	if (tea > 0.02) {
		float st = sqrt(max(1.0 - wn.y * wn.y, 0.0)) / max(wn.y, 0.05); float u = v_w.y / (st < 0.38 ? 0.6 : 1.2); float fw = fwidth(v_w.y) / (st < 0.38 ? 0.6 : 1.2);
		float f = abs(fract(u) - 0.5) * 2.0; float vis = clamp(1.35 - fw * 1.7, 0.0, 1.0); float bush = mix(0.62, smoothstep(0.28, 0.52, f), vis);
		col *= mix(vec3(1.0), mix(vec3(0.46, 0.44, 0.40), vec3(1.10), bush), tea);
		vec2 g = wn.xz / max(length(wn.xz), 0.001); wn = normalize(wn + vec3(g.x, 0.0, g.y) * sin(u * TAU) * 0.45 * tea * vis);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
#ifdef HIGH
	vec3 dn = mix(texture(ground_n, vec3(v_w.xz * 0.21, base_layers.x)).xyz, textureGrad(ground_n, vec3(p * sc, id), gx * sc, gy * sc).xyz, t) * 2.0 - 1.0;
	float nk = mix(0.8, 1.3, t) * (1.0 - smoothstep(35.0, 130.0, dist) * 0.95);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn + vec3(dn.x, 0.0, -dn.y) * nk), 0.0)).xyz);
#endif
#ifdef DUST
	FOG = dust_fog(v_w);
#endif
	ALBEDO = col; AO = lm.a; ROUGHNESS = 1.0; SPECULAR = 0.0;
	if (lamps > 0.0) EMISSION = col * texture(pool_map, muv).rgb * lamps;
}
void light() { DIFFUSE_LIGHT += LAM(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0) * LIGHT_COLOR / PI; }
