shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;
// Sparks (added light) and stones or grass bits (solid) in one draw call. COLOR.a: 0..1 spark, 2..3 solid.
varying flat vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	if (tint.a > 1.5) {
		float a = smoothstep(1.0, 0.7, dot(q, q)) * (tint.a - 2.0);
		ALBEDO = tint.rgb * (1.0 - 0.35 * UV.y) * a;
		ALPHA = a;
	} else {
		ALBEDO = tint.rgb * (1.0 - abs(q.x)) * UV.y * tint.a * 2.0;
		ALPHA = 0.0;
	}
}
