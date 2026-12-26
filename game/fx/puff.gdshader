shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Tyre smoke and dust: camera-facing puffs lit by the sun and sky. Colours are display-space, like the world's.
// COLOR: tint and opacity. INSTANCE_CUSTOM: spin (rad), shape a + 4 * shape b, age 0..1, centre height over the ground.
uniform sampler2D puff : filter_linear_mipmap, repeat_disable; // game/fx/build/make_puffs.gd
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_col = vec3(0.4);
uniform vec3 sky_col = vec3(0.5);
uniform bool two_shapes = true; // Low draws one texture read per pixel
uniform float back_glow = 0.0; // 1 with the sun low: dust between it and the eye lights up
uniform float top = 1.0;        // brightest channel: 1 on Low, which cannot store more; higher where glow can use it
uniform float max_view = 0.7;   // largest puff width, as a share of its distance

varying flat vec4 tint;
varying flat vec3 sun; // towards the sun, in the turned sprite's own axes
varying flat vec2 age; // blend to the second shape, thinning
varying vec4 uv;
varying float up;
varying flat float through;

vec2 tile(float i) { return vec2(mod(i, 2.0), floor(i * 0.5)) * 0.5; }

void vertex() {
	vec4 c = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	float dist = max(-c.z, 0.01);
	float s = min(length(MODEL_MATRIX[0].xyz), dist * max_view);
	tint = COLOR;
	// Puffs drifting into the lens would cover the whole screen: fade them, then drop them entirely.
	tint.a *= smoothstep(1.3, 4.0, dist);
	float co = cos(INSTANCE_CUSTOM.x);
	float si = sin(INSTANCE_CUSTOM.x);
	vec2 o = mat2(vec2(co, si), vec2(-si, co)) * VERTEX.xy * s;
	c.xy += o;
	POSITION = PROJECTION_MATRIX * c;
	// Depth of a point nearer the eye: the flat puff then rarely slices through the car or road.
	vec4 n = PROJECTION_MATRIX * vec4(c.xyz * (1.0 - min(s * 0.6, 1.3) / max(dist, 2.0)), 1.0);
	POSITION.z = n.z / n.w * POSITION.w;
	if (tint.a < 0.004) POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	// Height over the ground: the part that would hang below the road fades out.
	up = (INSTANCE_CUSTOM.w + dot(o, VIEW_MATRIX[1].xy)) / (0.10 + 0.07 * s);
	vec3 l = (VIEW_MATRIX * vec4(sun_dir, 0.0)).xyz;
	sun = vec3(co * l.x + si * l.y, co * l.y - si * l.x, l.z);
	through = back_glow * pow(max(dot(normalize(c.xyz), l), 0.0), 2.0);
	float b = floor(INSTANCE_CUSTOM.y * 0.25);
	uv = vec4(UV * 0.5 + tile(INSTANCE_CUSTOM.y - b * 4.0), UV * 0.5 + tile(b));
	age = vec2(smoothstep(0.1, 0.9, INSTANCE_CUSTOM.z), INSTANCE_CUSTOM.z * 0.42);
}

void fragment() {
	vec4 t = texture(puff, uv.xy);
	if (two_shapes) t = mix(t, texture(puff, uv.zw), age.x);
	vec2 n = t.gb * 2.0 - 1.0;
	float lit = clamp(dot(n, sun.xy) + (1.0 - 0.5 * dot(n, n)) * sun.z * 0.6 + 0.45, 0.0, 1.3);
	// Looking towards the sun, thin smoke glows.
	lit += max(-sun.z, 0.0) * (1.0 - t.r) * 0.55;
	lit += through * (3.1 - 1.7 * t.r);
	float low = clamp(up, 0.0, 1.0);
	ALBEDO = tint.rgb * (sky_col * (0.66 + 0.34 * t.a) + sun_col * lit * (0.5 + 0.6 * t.a)) * (0.78 + 0.22 * low);
	// Scale all three down together: cut off one by one, bright dust turns yellow-green.
	ALBEDO /= max(max(ALBEDO.r, ALBEDO.g) * 1.08 / top, 1.0);
	ALPHA = smoothstep(age.y, age.y + 0.80, t.r) * tint.a * low;
}
