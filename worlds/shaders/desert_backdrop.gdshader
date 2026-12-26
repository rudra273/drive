shader_type spatial;
render_mode specular_disabled, shadows_disabled;
// backdrop.gdshader for dusty worlds: the far land drowns in the same air as everything else.
#define DUST
#include "ow_common.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable; varying vec3 v_w;
void vertex() { v_w = VERTEX; }
void fragment() { vec4 n = texture(noise_tex, v_w.xz * 0.0011); vec4 m = texture(noise_tex, v_w.xz * 0.006); ALBEDO = COLOR.rgb * (0.82 + 0.30 * n.g) * (0.88 + 0.24 * m.b); ROUGHNESS = 1.0; FOG = dust_fog(v_w); }
void light() { DIFFUSE_LIGHT += LAM(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * LIGHT_COLOR / PI; }
