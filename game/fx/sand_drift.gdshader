shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Thin sand streaming over the ground: long flat patches, moved here so that the script only touches one when it is born.
// INSTANCE_CUSTOM: birth time, life, seed, strength. Colours are display-space, like the world's.
uniform sampler2D grain : hint_default_black, filter_linear_mipmap, repeat_enable; // car/tex_dirt.res
uniform float now = 0.0;
uniform float speed = 8.0;
uniform vec3 col = vec3(0.8, 0.65, 0.48);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform float back_glow = 0.0; // how strongly it lights up against a low sun
varying vec2 at;   // metres in the patch
varying vec2 edge; // -1..1
varying flat vec2 life;
varying float gain;
void vertex() {
	float age = now - INSTANCE_CUSTOM.x;
	float k = age / INSTANCE_CUSTOM.y;
	vec3 v = VERTEX;
	edge = vec2(v.x, v.z) * 2.0;
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), 1.0, length(MODEL_MATRIX[2].xyz));
	at = vec2(v.x * size.x, v.z * size.z) + INSTANCE_CUSTOM.z * 37.0;
	v.x += age * speed / size.x;
	vec4 c = MODELVIEW_MATRIX * vec4(v, 1.0);
	life = vec2(sin(3.14159 * clamp(k, 0.0, 1.0)) * INSTANCE_CUSTOM.w, age);
	// Not right under the lens, where one patch would cover the screen.
	life.x *= smoothstep(3.0, 9.0, -(VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).z);
	gain = 1.0 + back_glow * pow(max(dot(normalize(c.xyz), (VIEW_MATRIX * vec4(sun_dir, 0.0)).xyz), 0.0), 3.0);
	POSITION = PROJECTION_MATRIX * vec4(c.xyz * 0.995, 1.0);
	if (k >= 1.0 || life.x < 0.004) POSITION = vec4(2.0, 2.0, 2.0, 1.0);
}
void fragment() {
	// Streaks run with the wind and slip through the patch at their own pace.
	vec4 a = texture(grain, vec2(at.x * 0.035 - life.y * 0.10, at.y * 0.30));
	float s = smoothstep(0.42, 0.64, a.r * 0.8 + a.g * 0.2);
	vec2 e = max(1.0 - edge * edge, 0.0);
	ALBEDO = col * gain * (1.18 + 0.2 * a.g);
	ALBEDO /= max(max(ALBEDO.r, ALBEDO.g) * 1.05, 1.0);
	ALPHA = min(s * e.x * e.y * life.x * 1.25, 0.85);
}
