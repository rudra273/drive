shader_type spatial;
render_mode specular_disabled, shadows_disabled;
#include "air.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 v_w;
void vertex() { v_w = VERTEX; }
void fragment() { vec4 n = texture(noise_tex, v_w.xz * 0.0011); vec4 m = texture(noise_tex, v_w.xz * 0.006); ALBEDO = pow(COLOR.rgb, vec3(0.4545)) * vec3(0.74, 0.76, 0.80) * (0.80 + 0.36 * n.g) * (0.88 + 0.24 * m.b); ROUGHNESS = 1.0; FOG = air_fog(v_w, CAMERA_POSITION_WORLD); }
void light() { DIFFUSE_LIGHT += sqrt(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * LIGHT_COLOR / PI; }
