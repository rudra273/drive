render_mode specular_disabled;
#include "common.gdshaderinc"
uniform sampler2D macro_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D control_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2DArray ground : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 v_w;
varying float v_sun;
void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	TANGENT = normalize(vec3(NORMAL.y, -NORMAL.x, 0.0));
	BINORMAL = cross(NORMAL, TANGENT);
}
void fragment() {
	vec2 muv = map_uv(v_w);
	vec3 col = texture(macro_tex, muv).rgb;
	vec3 sh = texture(shadow_map, muv).rgb;
	float dist = length(v_w - cam_pos);
	v_sun = baked_sun(sh, dist);
#ifndef FAR
	vec4 ctl = texture(control_tex, muv);
	vec3 n = normalize(cross(dFdy(v_w), dFdx(v_w)));
	float sh_w = COLOR.a > 0.5 ? 0.0 : COLOR.r; // terrain chunks carry no colour (reads as white)
	float gr = clamp(sh_w * 1.25 - 0.15 + (texture(noise_tex, v_w.xz * 0.11).g - 0.5) * 0.9 * step(0.02, sh_w), 0.0, 1.0);
	col = mix(col, vec3(0.405, 0.375, 0.325), gr * 0.85);
	float rock = ctl.r * (1.0 - gr);
	float grav = max(ctl.g, gr);
	float sand = ctl.b;
	float ov = rock; float id = 2.0; float sc = 0.15;
	if (grav > ov) { ov = grav; id = 3.0; sc = 0.42; }
	if (sand > ov) { ov = sand; id = 4.0; sc = 0.33; }
	vec3 dx = dFdx(v_w); vec3 dy = dFdy(v_w);
	vec2 p = v_w.xz; vec2 gx = dx.xz; vec2 gy = dy.xz;
	vec3 an = abs(n);
	if (id < 2.5 && an.y < 0.74) {
		if (an.x > an.z) { p = vec2(v_w.z, -v_w.y); gx = vec2(dx.z, -dx.y); gy = vec2(dy.z, -dy.y); }
		else { p = vec2(v_w.x, -v_w.y); gx = vec2(dx.x, -dx.y); gy = vec2(dy.x, -dy.y); }
	}
	vec4 o = textureGrad(ground, vec3(p * sc, id), gx * sc, gy * sc);
	vec4 a = texture(ground, vec3(v_w.xz * 0.21, 0.0));
#ifndef LOW
	vec4 b = texture(ground, vec3(v_w.xz * 0.27, 1.0));
	a = mix(a, b, smoothstep(0.25, 0.75, ctl.a + (b.a - a.a) * 0.6));
	if (id < 2.5) { float k = 0.27; o = mix(o, textureGrad(ground, vec3(p * sc * k + 0.37, id), gx * sc * k, gy * sc * k), 0.45); }
#endif
	float t = clamp((ov - 0.5) * 2.2 + 0.5 + (o.a - a.a) * 1.6, 0.0, 1.0) * step(0.03, ov);
	vec3 det = mix(a.rgb, o.rgb, t) * DET;
	// fine tiles fade out before they can shimmer into stripes; a slow irregular tone takes over
	vec4 big = texture(noise_tex, v_w.xz * 0.0125);
	vec4 mid = texture(noise_tex, v_w.xz * 0.071);
	col *= mix(det, vec3(1.0), max(0.10, smoothstep(35.0, 150.0, dist) * (1.0 - 0.6 * t)));
	col *= mix(0.84, 1.14, big.g) * mix(0.90, 1.10, mid.g);
#ifdef HIGH
	vec3 na = texture(ground_n, vec3(v_w.xz * 0.21, 0.0)).xyz;
	vec3 no = textureGrad(ground_n, vec3(p * sc, id), gx * sc, gy * sc).xyz;
	NORMAL_MAP = mix(na, no, t);
	NORMAL_MAP_DEPTH = mix(0.8, 1.5, t) * (1.0 - smoothstep(30.0, 120.0, dist) * 0.9);
#endif
#endif
	ALBEDO = col;
	AO = sqrt(sh.b);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
void light() {
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * v_sun * LIGHT_COLOR / PI;
}
