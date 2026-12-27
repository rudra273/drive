shader_type spatial;
// concrete / stone structures. COLOR: r shade, g indoor, b stone, a uses baked terrain shadow
#include "common.gdshaderinc"
uniform sampler2DArray ground : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 v_w; varying float v_sun;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 sh = mix(vec3(1.0), texture(shadow_map, map_uv(v_w)).rgb, COLOR.a);
	float stone = step(0.5, COLOR.b);
	v_sun = mix(baked_sun(sh, length(v_w - cam_pos)), 1.0, 0.35 * stone) * (1.0 - COLOR.g);
	vec3 d = texture(ground, vec3(UV, 6.0 - stone)).rgb * DET;
	float n = texture(noise_tex, vec2(UV.x * 0.13, UV.y * 0.5)).r;
	vec3 c = d * mix(vec3(0.615, 0.605, 0.585), vec3(0.545, 0.515, 0.47), stone) * COLOR.r * mix(0.84, 1.10, n);
	ALBEDO = c; ROUGHNESS = 0.9; SPECULAR = 0.25; FOG = air_fog(v_w, CAMERA_POSITION_WORLD);
	AO = mix(mix(sqrt(sh.b), 1.0, 0.4), 0.35, COLOR.g);
	EMISSION = c * vec3(1.0, 0.86, 0.62) * COLOR.g * 0.75;
}
void light() { DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * v_sun * LIGHT_COLOR / PI; }
