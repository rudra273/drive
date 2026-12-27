render_mode specular_disabled;
#define DUST
#include "ow_common.gdshaderinc"
// Green Countryside: terrain.gdshaderinc with field rows, bare soil and paving instead of rock walls.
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
	float dist = length(v_w - cam_pos); v_sun = sun_of(lm.rgb); vec2 p = v_w.xz;
	vec3 nt = texture(norm_tex, muv).xyz * 2.0 - 1.0; vec3 wn = normalize(vec3(nt.x, nt.z, -nt.y));
	vec4 big = texture(noise_tex, p * 0.0125); vec4 mid = texture(noise_tex, p * 0.071);
	// control: r crop rows, g gravel, b bare soil, r and g together paving. macro alpha: direction of the rows, one of 16
	float n = (mid.g - 0.5) * 0.7; float pave = smoothstep(0.35, 0.65, min(ctl.r, ctl.g)); float grav = clamp(ctl.g + n * step(0.02, ctl.g), 0.0, 1.0); float soil = ctl.b; float crop = ctl.r * (1.0 - pave);
	float th = floor(texelFetch(macro_tex, clamp(ivec2(muv * 1024.0), ivec2(0), ivec2(1023)), 0).a * 15.0 + 0.5) * PI / 16.0; vec2 ac = vec2(-sin(th), cos(th)); float u = dot(p, ac) + (mid.r - 0.5) * 0.12; float fw = abs(dot(dFdx(p), ac)) + abs(dot(dFdy(p), ac));
	float furrow = smoothstep(0.88, 0.97, soil); float per = mix(0.62, 1.05, step(0.5, furrow)); float ph = u / per * TAU; float vis = clamp(1.4 - fw / per * 2.2, 0.0, 1.0); float row = max(crop, furrow) * vis;
	float ov = grav; float id = layers.y; float sc = 0.37;
	if (soil > ov) { ov = soil; id = layers.z; sc = 0.23; }
	if (pave > 0.5) { ov = 1.0; id = 5.0; sc = 0.42; }
	vec4 o = texture(ground, vec3(p * sc, id));
	vec4 a = texture(ground, vec3(p * 0.31, base_layers.x));
#ifndef LOW
	vec4 b = texture(ground, vec3(p.yx * 0.13 + 0.37, base_layers.y));
	a = mix(a, b, 0.55 * smoothstep(0.35, 0.65, big.b + (b.a - a.a) * 0.6));
#endif
	float t = clamp((ov - 0.5) * 2.2 + 0.5 + (o.a - a.a) * 1.6, 0.0, 1.0) * step(0.03, ov); t = max(t, pave);
	vec3 det = mix(a.rgb, o.rgb, t) * DET; float dl = dot(det, vec3(0.33)); det = mix(vec3(dl), det, 0.6);
	// fine tiles fade out before they can shimmer; slow irregular tones take over
	col *= mix(det, vec3(1.0), max(0.08, smoothstep(45.0, 190.0, dist) * (1.0 - 0.45 * t)));
	col *= mix(0.86, 1.12, big.g) * mix(0.92, 1.08, mid.g) * mix(0.94, 1.06, texture(noise_tex, p.yx * 0.0023).r);
	float grass = (1.0 - t) * (1.0 - crop); col *= mix(vec3(1.0), mix(vec3(1.07, 1.02, 0.88), vec3(0.92, 1.0, 1.0), smoothstep(0.3, 0.7, big.r + (mid.b - 0.5) * 0.5)), grass);
	// rows, furrows and the wheel tracks a tractor leaves every 18 m
	col *= mix(1.0, 0.80 + 0.34 * (0.5 + 0.5 * cos(ph)), row);
	float tr = abs(abs(fract(u / 18.0) * 18.0 - 9.0) - 0.95); col *= 1.0 - 0.38 * crop * (1.0 - soil) * clamp((0.30 - tr) / max(fw, 0.05) + 0.5, 0.0, 1.0) * min(1.0, 0.6 / max(fw, 0.01));
	col *= 1.0 - 0.5 * smoothstep(0.9, 0.98, crop) * (1.0 - smoothstep(25.0, 75.0, dist)); // shade between the standing wheat
	wn = normalize(wn + vec3(ac.x, 0.0, ac.y) * sin(ph) * furrow * vis * 0.45);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
#ifdef HIGH
	vec3 dn = mix(texture(ground_n, vec3(p * 0.31, base_layers.x)).xyz, texture(ground_n, vec3(p * sc, id)).xyz, t) * 2.0 - 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn + vec3(dn.x, 0.0, -dn.y) * mix(0.8, 1.2, t) * (1.0 - smoothstep(35.0, 130.0, dist) * 0.95)), 0.0)).xyz);
#endif
	FOG = dust_fog(v_w); ALBEDO = col; AO = lm.a; ROUGHNESS = 1.0; SPECULAR = 0.0;
	if (lamps > 0.0) EMISSION = col * texture(pool_map, muv).rgb * lamps;
}
void light() { DIFFUSE_LIGHT += LAM(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0) * LIGHT_COLOR / PI; }
