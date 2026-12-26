shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Water thrown up by the wheels. MODEL_MATRIX: [0].x size, [1] velocity, which the clump is drawn out along.
// COLOR.a opacity. INSTANCE_CUSTOM: tile, age 0..1, height over the water, mirrored or not.
uniform sampler2D sheet : filter_linear_mipmap, repeat_disable; // game/fx/build/make_spray.gd
uniform vec3 light = vec3(0.8);
varying flat vec2 look; // opacity, age
varying float over;

void vertex() {
	vec4 c = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	float dist = max(-c.z, 0.01);
	float s = min(MODEL_MATRIX[0].x, dist * 0.6);
	vec3 v = (VIEW_MATRIX * vec4(MODEL_MATRIX[1].xyz, 0.0)).xyz;
	float l = length(v.xy);
	vec2 up = l > 0.2 ? v.xy / l : vec2(0.0, 1.0);
	vec2 o = (vec2(up.y, -up.x) * VERTEX.x * INSTANCE_CUSTOM.w + up * VERTEX.y * (1.0 + min(l * 0.09, 0.9))) * s;
	c.xy += o;
	POSITION = PROJECTION_MATRIX * c;
	look = vec2(COLOR.a * smoothstep(0.8, 2.6, dist), INSTANCE_CUSTOM.y);
	if (look.x < 0.004) POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	over = (INSTANCE_CUSTOM.z + dot(o, VIEW_MATRIX[1].xy)) / 0.12;
	UV = UV * 0.5 + vec2(mod(INSTANCE_CUSTOM.x, 2.0), floor(INSTANCE_CUSTOM.x * 0.5)) * 0.5;
}

void fragment() {
	vec4 t = texture(sheet, UV);
	// Thin parts go first: a sheet of water breaks up into drops.
	float cut = look.y * 0.55;
	ALBEDO = min(light * (0.74 + 0.40 * t.g), vec3(1.0));
	ALPHA = smoothstep(cut, cut + 0.34, t.r) * look.x * clamp(over, 0.0, 1.0);
}
