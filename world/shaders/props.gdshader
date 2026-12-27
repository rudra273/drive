shader_type spatial;
#include "common.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform float lamps = 0.0;
varying vec3 v_sh;
void vertex() { vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; v_sh = textureLod(shadow_map, map_uv(w), 0.0).rgb; }
void fragment() {
	vec3 t = texture(atlas, UV).rgb;
	float em = step(0.94, UV.y) * step(0.88, UV.x) * step(UV.x, 0.935);
	float indoor = em * step(0.75, COLOR.a);
	ALBEDO = t * COLOR.rgb * (1.0 - em); ROUGHNESS = 0.55; SPECULAR = 0.45; METALLIC = 0.0; FOG = air_fog((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD); AO = mix(v_sh.b, 1.0, 0.5);
	EMISSION = COLOR.rgb * em * (indoor * 3.5 + (1.0 - indoor) * lamps);
}
void light() {
	float s = ATTENUATION * v_sh.r * mix(1.0, v_sh.g, rt_shadow > 0.0 ? 0.0 : 0.7);
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * s * LIGHT_COLOR / PI;
	float nh = clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0);
	SPECULAR_LIGHT += pow(nh, 40.0) * 0.35 * s * LIGHT_COLOR / PI;
}
