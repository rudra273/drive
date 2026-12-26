shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled;
// The open door of the bus, a hand's breadth in front of the closed one in the body: a lit stairwell between two leaves folded aside.
// UV.x 0 = front edge .. 1 = back edge, UV.y 0 = top .. 1 = sill.
uniform float open : hint_range(0.0, 1.0) = 0.0;
uniform float lamp = 0.35;

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0; // 0 in the middle .. 1 at the frame
	float gap = open * 0.86;
	if (x > gap + 0.07) discard;
	bool leaf = x > gap;
	float step_at = fract(clamp((UV.y - 0.62) / 0.38, 0.0, 0.999) * 3.0);
	bool stairs = UV.y > 0.62;
	vec3 inside = mix(vec3(0.16, 0.15, 0.135), vec3(0.035, 0.035, 0.04), smoothstep(0.0, 0.62, UV.y));
	if (stairs) inside = step_at < 0.16 ? vec3(0.62, 0.40, 0.03) : vec3(0.045, 0.046, 0.05) * (1.4 - step_at);
	// A grab rail on the back side.
	if (abs(UV.x - 0.80) < 0.018 && UV.y > 0.18 && UV.y < 0.80) inside = vec3(0.72, 0.42, 0.03);
	ALBEDO = leaf ? vec3(0.012) : inside;
	EMISSION = leaf ? vec3(0.0) : inside * lamp;
	ROUGHNESS = leaf ? 0.3 : 0.85;
}
