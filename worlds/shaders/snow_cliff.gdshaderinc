render_mode specular_disabled;
// Snow Mountains rock walls with snow on the ledges and blue ice in the clefts. COLOR: rgb = sun visibility per time of day at this height, a = occlusion.
#define DUST
#include "ow_common.gdshaderinc"
#include "strata.gdshaderinc"
uniform sampler2DArray ground : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_disable;
uniform float rock_layer = 2.0;
varying vec3 v_w; varying vec3 v_n; varying float v_sun;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; v_n = NORMAL; }
void fragment() {
	float dist = length(v_w - cam_pos); vec3 dx = dFdx(v_w); vec3 dy = dFdy(v_w);
	vec3 fn = normalize(cross(dy, dx)); vec3 wn = normalize(v_n); if (dot(fn, wn) < 0.0) fn = -fn; wn = normalize(mix(fn, wn, 0.45));
	vec3 an = abs(wn); vec2 p; vec2 gx; vec2 gy; vec3 tu; // tu: world direction of texture u
	if (an.y > 0.72) { p = v_w.xz; gx = dx.xz; gy = dy.xz; tu = vec3(1.0, 0.0, 0.0); }
	else if (an.x > an.z) { p = vec2(v_w.z, -v_w.y); gx = vec2(dx.z, -dx.y); gy = vec2(dy.z, -dy.y); tu = vec3(0.0, 0.0, 1.0); }
	else { p = vec2(v_w.x, -v_w.y); gx = vec2(dx.x, -dx.y); gy = vec2(dy.x, -dy.y); tu = vec3(1.0, 0.0, 0.0); }
	vec4 big = texture(noise_tex, vec2(p.x * 0.011, p.y * 0.021)); vec4 streak = texture(noise_tex, vec2(p.x * 0.055, p.y * 0.006));
	vec3 c = strata(v_w, (big.r - 0.5) * 0.9);
	vec4 a = textureGrad(ground, vec3(p * 0.16, rock_layer), gx * 0.16, gy * 0.16);
	vec4 b = textureGrad(ground, vec3(p.x * 0.043 + 0.3, p.y * 0.075, rock_layer), gx * vec2(0.043, 0.075), gy * vec2(0.043, 0.075));
	vec3 det = mix(a.rgb, vec3(0.53), smoothstep(60.0, 260.0, dist) * 0.7) * DET * mix(vec3(1.0), b.rgb * DET, 0.75);
	c *= det * mix(0.80, 1.14, big.g);
	c *= mix(1.0, 0.72 + 0.5 * streak.g, smoothstep(0.6, 0.25, an.y) * 0.8);
	float ice = smoothstep(0.60, 0.72, streak.b + (big.b - 0.5) * 0.3) * smoothstep(0.55, 0.3, an.y); c = mix(c, vec3(0.50, 0.64, 0.72) * mix(0.8, 1.2, streak.g), ice * 0.75);
	float sn = smoothstep(0.40, 0.56, wn.y + (a.a - 0.5) * 0.5 + (big.g - 0.5) * 0.35); c = mix(c, texture(macro_tex, map_uv(v_w)).rgb * mix(vec3(1.0), a.rgb * DET, 0.12), sn);
	c *= mix(vec3(0.80, 0.915, 1.10), vec3(1.0), clamp(sun_of(COLOR.rgb), 0.0, 1.0));
	ALBEDO = c; AO = COLOR.a; ROUGHNESS = 1.0; SPECULAR = 0.0; v_sun = sun_of(COLOR.rgb); FOG = dust_fog(v_w);
	vec3 nn = wn;
#ifndef LOW
	vec3 dn = textureGrad(ground_n, vec3(p * 0.16, rock_layer), gx * 0.16, gy * 0.16).xyz * 2.0 - 1.0; nn = normalize(wn + (tu * dn.x + vec3(0.0, 1.0, 0.0) * dn.y) * 1.1 * (1.0 - smoothstep(60.0, 220.0, dist)));
#endif
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	if (lamps > 0.0) EMISSION = ALBEDO * texture(pool_map, map_uv(v_w)).rgb * lamps * 0.6;
}
void light() { DIFFUSE_LIGHT += LAM(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0) * LIGHT_COLOR / PI; }
