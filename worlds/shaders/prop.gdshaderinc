// Man-made things. UV: albedo texture. COLOR rgb: tint, a < 1: glows at night (1 - a = strength). Instance colour multiplies COLOR.
#include "ow_common.gdshaderinc"
#include "lod.gdshaderinc"
uniform sampler2D albedo_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float instanced = 1.0; uniform float gloss = 0.35; uniform float rough = 0.6;
varying vec4 v_l; varying vec3 v_pool;
#ifdef DUST
varying vec4 v_fog;
#endif
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; vec3 o = MODEL_MATRIX[3].xyz; v_l = textureLod(light_map, map_uv(w), 0.0);
	v_l.x = mix(sun_at(v_l.rgb, w), 1.0, instanced * smoothstep(6.0, 22.0, w.y - o.y)); v_pool = lamps > 0.0 ? textureLod(pool_map, map_uv(w), 0.0).rgb * lamps * exp(-max(w.y - o.y, 0.0) * 0.16 * instanced) : vec3(0.0);
	if (instanced > 0.5) VERTEX *= lod_scale(o, cam_pos);
#ifdef DUST
	v_fog = dust_fog(w);
#endif
}
void fragment() { vec3 t = texture(albedo_tex, UV).rgb * COLOR.rgb; float e = clamp(1.0 - COLOR.a, 0.0, 1.0); ALBEDO = t; ROUGHNESS = rough; SPECULAR = 0.4; AO = mix(v_l.a, 1.0, 0.4); EMISSION = t * (v_pool + e * min(lamps, 1.0) * 3.0);
#ifdef DUST
	FOG = v_fog;
#endif
}
void light() {
	float s = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_l.x : 1.0); DIFFUSE_LIGHT += LAM(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * s * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0), 40.0) * gloss * s * LIGHT_COLOR / PI;
}
