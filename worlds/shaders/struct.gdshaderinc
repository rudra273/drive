// Static concrete, stone and wood. UV in metres. COLOR: rgb tint, a: 1 outside, 0 inside a tunnel (lamp lit). UV2.x: ground texture layer, UV2.y: self-light
#include "ow_common.gdshaderinc"
uniform sampler2DArray ground : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 v_w; varying float v_sun;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 lm = texture(light_map, map_uv(v_w)); float ind = 1.0 - COLOR.a; v_sun = sun_at(lm.rgb, v_w) * COLOR.a;
	float n = texture(noise_tex, vec2(UV.x * 0.13, UV.y * 0.5)).r; vec3 c = texture(ground, vec3(UV * 0.33, floor(UV2.x + 0.5))).rgb * DET * COLOR.rgb * mix(0.82, 1.10, n);
	ALBEDO = c; ROUGHNESS = 0.9; SPECULAR = 0.25; AO = mix(mix(lm.a, 1.0, 0.4), 0.35, ind); EMISSION = c * vec3(1.0, 0.86, 0.62) * ind * 0.75 + COLOR.rgb * UV2.y + c * texture(pool_map, map_uv(v_w)).rgb * lamps * COLOR.a;
#ifdef DUST
	FOG = dust_fog(v_w);
#endif
}
void light() { DIFFUSE_LIGHT += LAM(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0) * LIGHT_COLOR / PI; }
