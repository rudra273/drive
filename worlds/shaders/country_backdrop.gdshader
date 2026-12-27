shader_type spatial;
render_mode specular_disabled, shadows_disabled;
// Far hills beyond the map: the field patchwork goes on, with hedge lines and woods. COLOR.rgb tint, COLOR.a wooded (0 .. 1).
#define DUST
#include "ow_common.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable; varying vec3 v_w;
float h12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void vertex() { v_w = VERTEX; }
void fragment() {
	vec2 p = v_w.xz; vec4 n = texture(noise_tex, p * 0.00031); vec4 m = texture(noise_tex, p * 0.0043);
	vec2 q = p + (n.rg - 0.5) * 420.0; float c = cos(0.35), s = sin(0.35); q = vec2(c * q.x - s * q.y, s * q.x + c * q.y);
	q.y /= 170.0; float r = floor(q.y); q.x = q.x / mix(150.0, 290.0, h12(vec2(r, 3.0))) + h12(vec2(r, 9.0)) * 7.0; vec2 f = fract(q); float k = h12(vec2(floor(q.x), r) + 0.5);
	vec3 col = k < 0.40 ? vec3(0.35, 0.44, 0.19) : k < 0.62 ? vec3(0.42, 0.49, 0.21) : k < 0.78 ? vec3(0.29, 0.40, 0.18) : k < 0.90 ? vec3(0.66, 0.56, 0.30) : vec3(0.42, 0.33, 0.23);
	vec2 e = min(f, 1.0 - f) * vec2(220.0, 170.0); vec2 fw = fwidth(p); float w = max(fw.x, fw.y); float line = clamp((7.0 - min(e.x, e.y)) / max(w * 0.7, 3.0) + 0.5, 0.0, 1.0) * min(1.0, 14.0 / max(w, 1.0));
	vec3 wood = vec3(0.17, 0.24, 0.10) * (0.72 + 0.56 * m.b);
	col = mix(col, wood, line * 0.85); float wd = smoothstep(0.46, 0.54, COLOR.a + (n.b - 0.5) * 0.9 + (m.g - 0.5) * 0.12); col = mix(col, wood, wd);
	ALBEDO = col * COLOR.rgb * (0.86 + 0.24 * m.g); ROUGHNESS = 1.0; FOG = dust_fog(v_w);
}
void light() { DIFFUSE_LIGHT += LAM(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * LIGHT_COLOR / PI; }
