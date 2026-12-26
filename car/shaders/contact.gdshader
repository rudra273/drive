shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, blend_mix, fog_disabled;
uniform sampler2D tex : hint_default_black, filter_linear, repeat_disable;
uniform float strength = 0.95;
void vertex() {
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0) * vec4(vec3(0.985), 1.0));   // pulled 1.5 % towards the camera
}
void fragment() {
	ALBEDO = vec3(0.0);
	float s = texture(tex, UV).r;
	s = min(s * 1.05, 1.0);
	ALPHA = (1.0 - (1.0 - s) * sqrt(1.0 - s)) * strength; // fuller penumbra: on Low this is the car's only shadow
}
