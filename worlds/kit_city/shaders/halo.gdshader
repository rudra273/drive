shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Camera-facing glow around lamp heads. Instance colour = light colour. No texture.
uniform float lamps = 0.0;
varying vec2 v_p;
varying float v_a;
void vertex() {
	v_p = UV * 2.0 - 1.0;
	vec3 c = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float d = length(c);
	v_a = lamps * smoothstep(420.0, 160.0, d) * smoothstep(2.0, 9.0, d);
	c += vec3(v_p * (2.0 + min(d, 200.0) * 0.016), 0.0) + normalize(-c) * 0.6;
	POSITION = lamps > 0.01 ? PROJECTION_MATRIX * vec4(c, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
}
void fragment() {
	float q = length(v_p); float r = clamp(1.0 - q * 1.6, 0.0, 1.0); float h = clamp(1.0 - q, 0.0, 1.0); // core, and the lit haze round it
	ALBEDO = COLOR.rgb * (pow(r, 3.0) * 0.55 + pow(r, 14.0) * 1.6 + h * h * 0.24) * v_a;
}
