shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Lamp glow: billboards expanded in the vertex shader. COLOR.rgb tint, NORMAL = lamp direction, UV = corner.
uniform float head = 0.0;
uniform float tail = 0.0;
varying vec3 tint;
void vertex() {
	vec3 c = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float face = max(dot(n, normalize(-c)), 0.0);
	bool front = COLOR.b > 0.5;
	float k = (front ? head : tail) * face * face;
	tint = COLOR.rgb * k;
	float size = (front ? 0.62 : 0.42) * (0.6 + 0.02 * length(c)) * step(0.001, k);
	POSITION = PROJECTION_MATRIX * vec4(c * 0.97 + vec3((UV - 0.5) * vec2(2.2, 1.0) * size, 0.0), 1.0);
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = clamp(1.0 - length(p), 0.0, 1.0);
	ALBEDO = tint * (d * d * d * 0.8 + pow(d, 12.0) * 1.2);
}
