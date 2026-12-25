shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_back;
uniform float density = 0.62;
#include "res://car/shaders/ground.gdshaderinc"
void fragment() {
	float nv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float f = pow(1.0 - nv, 5.0);
	ALBEDO = vec3(0.003, 0.004, 0.005);
	METALLIC = 0.0;
	SPECULAR = 0.75;
	ROUGHNESS = 0.02;
	ALPHA = clamp(mix(density, 1.0, f), 0.0, 1.0);
	EMISSION = vec3(0.0);
	GROUND_REFLECTION(normalize(NORMAL), 0.0)
}
