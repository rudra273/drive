shader_type spatial;
render_mode specular_disabled, shadows_disabled;
// Far peaks: snow, rock on steep faces, dark forest low down.
#define DUST
#include "ow_common.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable; varying vec3 v_w; varying vec3 v_n;
void vertex() { v_w = VERTEX; v_n = NORMAL; }
void fragment() {
	vec4 n = texture(noise_tex, v_w.xz * 0.0011); vec4 m = texture(noise_tex, v_w.zx * 0.0031); float ny = normalize(v_n).y;
	vec4 f = texture(noise_tex, vec2(v_w.x * 0.8 - v_w.z * 0.6, v_w.x * 0.6 + v_w.z * 0.8) * 0.0062);
	float rk = smoothstep(0.90, 0.66, ny + (n.g - 0.5) * 0.18 + (m.b - 0.5) * 0.16) * smoothstep(0.36, 0.62, f.g * 0.65 + m.r * 0.35);
	vec3 c = mix(COLOR.rgb * vec3(0.94, 0.985, 1.03) * mix(0.95, 1.04, n.b), vec3(0.42, 0.45, 0.50) * mix(0.85, 1.15, m.g), rk * 0.85);
	float fo = smoothstep(270.0, 170.0, v_w.y + (n.r - 0.5) * 120.0) * smoothstep(0.38, 0.55, m.a * 0.5 + n.b * 0.5); ALBEDO = mix(c, vec3(0.27, 0.32, 0.335), fo * 0.8); ROUGHNESS = 1.0; FOG = dust_fog(v_w);
}
void light() { DIFFUSE_LIGHT += LAM(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * LIGHT_COLOR / PI; }
