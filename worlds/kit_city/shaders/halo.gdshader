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
	c += vec3(v_p * (1.1 + min(d, 200.0) * 0.012), 0.0) + normalize(-c) * 0.6;
	POSITION = lamps > 0.01 ? PROJECTION_MATRIX * vec4(c, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
}
void fragment() {
	float r = clamp(1.0 - length(v_p), 0.0, 1.0);
	ALBEDO = COLOR.rgb * (pow(r, 3.0) * 0.55 + pow(r, 14.0) * 1.6) * v_a;
}
