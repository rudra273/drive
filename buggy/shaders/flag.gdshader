shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Cloth that glows when the sun is behind it. COLOR = (occlusion, 1 cloth 0 pole, strip), UV = along, up the cloth.
#include "flag.gdshaderinc"
uniform sampler2D wear_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(0.72, 0.03, 0.02);
uniform vec3 ground_light = vec3(0.1);
varying float cloth;
void vertex() {
	cloth = COLOR.g;
	flag_vertex(VERTEX, NORMAL, COLOR.g, UV.x, COLOR.b);
}
void fragment() {
	if (cloth > 0.5) {
		float g = texture(wear_tex, UV * vec2(0.8, 0.5)).b;
		ALBEDO = cloth_color(UV.x, UV.y, tint, g);
	} else ALBEDO = vec3(0.05);
	ROUGHNESS = 1.0;
	EMISSION = ALBEDO * ground_light * 0.6;
}
void light() {
	float nl = dot(NORMAL, LIGHT);
	vec3 e = LIGHT_COLOR * ATTENUATION / 3.14159;
	DIFFUSE_LIGHT += e * max(nl * 0.8 + 0.2, 0.0);
	if (cloth > 0.5) {      // shining through: stronger the more you look into the sun
		float into = max(-dot(VIEW, LIGHT), 0.0);
		DIFFUSE_LIGHT += e * vec3(1.35, 0.85, 0.7) * max(-nl * 0.7 + 0.3, 0.0) * (0.55 + 1.5 * into * into * into);
	}
}
