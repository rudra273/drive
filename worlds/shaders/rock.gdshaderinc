render_mode specular_disabled;
// Boulders. UV2.x occlusion.
#include "ow_common.gdshaderinc"
#include "lod.gdshaderinc"
uniform sampler2D albedo_tex : filter_linear_mipmap; uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform vec3 tint = vec3(1.0); uniform float sat = 0.4; uniform float gain = 1.25;
varying float v_sun; varying float v_up; varying float v_ao; varying float v_r;
#ifdef DUST
varying vec4 v_fog;
#endif
void vertex() { vec3 o = MODEL_MATRIX[3].xyz; vec4 l = textureLod(light_map, map_uv(o), 0.0); v_sun = sun_at(l.rgb, o); v_ao = l.a; v_up = VERTEX.y; v_r = INSTANCE_CUSTOM.x; VERTEX *= lod_scale(o, cam_pos);
#ifdef DUST
	v_fog = dust_fog(o);
#endif
}
void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb; c = mix(vec3(dot(c, vec3(0.3, 0.6, 0.1))), c, sat) * gain; ALBEDO = c * tint * mix(0.88, 1.12, v_r) * mix(0.60, 1.0, smoothstep(-0.1, 0.5, v_up));
	NORMAL_MAP = texture(normal_tex, UV).xyz; AO = UV2.x * v_ao; ROUGHNESS = 1.0;
#ifdef DUST
	FOG = v_fog;
#endif
}
void light() { DIFFUSE_LIGHT += LAM(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0) * LIGHT_COLOR / PI; }
