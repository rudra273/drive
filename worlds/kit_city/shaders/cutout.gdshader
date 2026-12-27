shader_type spatial;
render_mode cull_disabled;
// Leaves and wire mesh of the street furniture.
#include "kit.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 v_w;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 t = texture(atlas, UV);
	float edge = abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), normalize(VERTEX)));   // leaf cards seen edge-on vanish
	if (t.a < 0.42 || edge < 0.13) discard;
	vec3 a = t.rgb * COLOR.rgb;
	ALBEDO = a; EMISSION = a * lamps * (night_amb * 3.0 + lamp_col * lamp_wall(v_w.y - NODE_POSITION_WORLD.y, v_w) * 0.50);
	ROUGHNESS = 0.8; SPECULAR = 0.0; FOG = kit_fog(v_w, CAMERA_POSITION_WORLD);
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
void light() { float d = dot(NORMAL, LIGHT); DIFFUSE_LIGHT += (clamp(d, 0.0, 1.0) * 0.8 + clamp(0.4 - 0.4 * d, 0.0, 1.0) * 0.45) * ATTENUATION * LIGHT_COLOR / PI; }
