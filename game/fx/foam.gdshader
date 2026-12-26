shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Foam and ripples left on the water behind the wheels. COLOR.a opacity. INSTANCE_CUSTOM: angle, age 0..1.
uniform sampler2D sheet : filter_linear_mipmap, repeat_disable; // the fourth tile of game/fx/build/make_spray.gd
uniform vec3 light = vec3(0.8);
varying flat vec2 look;

void vertex() {
	float co = cos(INSTANCE_CUSTOM.x);
	float si = sin(INSTANCE_CUSTOM.x);
	vec2 o = mat2(vec2(co, si), vec2(-si, co)) * VERTEX.xz;
	vec4 v = MODELVIEW_MATRIX * vec4(o.x, 0.0, o.y, 1.0);
	// Pulled towards the eye, like the skid marks: stays on top of the water at any distance.
	POSITION = PROJECTION_MATRIX * vec4(v.xyz * 0.996, 1.0);
	look = vec2(COLOR.a, INSTANCE_CUSTOM.y);
	if (look.x < 0.004) POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	UV = UV * 0.5 + 0.5;
}

void fragment() {
	vec4 t = texture(sheet, UV);
	float cut = look.y * 0.5;
	ALBEDO = min(light * 1.02, vec3(1.0));
	ALPHA = smoothstep(cut, cut + 0.4, t.r) * look.x;
}
