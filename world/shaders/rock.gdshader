shader_type spatial;
render_mode specular_disabled;
#include "common.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform float sat = 0.3;
uniform vec3 tint = vec3(1.0);
uniform float range = 160.0;
varying float v_sun; varying float v_y;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; v_y = w.y;
	vec3 sh = textureLod(shadow_map, map_uv(w), 0.0).rgb; v_sun = mix(sh.r, 1.0, 0.25);
	VERTEX *= 1.0 - smoothstep(range * 0.85, range, distance(o, cam_pos));
}
void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb; c = mix(vec3(dot(c, vec3(0.3, 0.6, 0.1))) * vec3(1.03, 1.0, 0.95) * 1.15, c, sat); ALBEDO = c * tint * mix(0.65, 1.0, smoothstep(0.2, 1.6, v_y));
	NORMAL_MAP = texture(normal_tex, UV).xyz; AO = UV2.x; ROUGHNESS = 1.0; FOG = air_fog((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD);
}
void light() { DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * v_sun * LIGHT_COLOR / PI; }
