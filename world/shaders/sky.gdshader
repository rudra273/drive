shader_type sky;
uniform sampler2D pano : filter_linear, repeat_enable;
uniform float rot = 0.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_col = vec3(1.0);
uniform vec3 horizon = vec3(0.5);
uniform float gain = 1.0;
void sky() {
	vec3 d = EYEDIR; float el = asin(clamp(d.y, -1.0, 1.0));
	vec2 uv = vec2(fract(atan(d.x, -d.z) / TAU + rot), clamp((PI * 0.5 - max(el, 0.004)) / PI * 1024.0 / 576.0, 0.001, 0.998));
	vec3 c = pow(textureLod(pano, uv, 0.0).rgb * gain, vec3(0.4545)); // HDR source to display space
	c = max(mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 1.45), vec3(0.0)); // display-space gain flattens the blue
	c = mix(c, horizon, smoothstep(0.035, -0.004, el) * 0.75);
	c *= mix(1.0, 0.75, smoothstep(0.0, -0.25, el));
	if (!AT_CUBEMAP_PASS) {
		float cs = dot(d, sun_dir);
		c += sun_col * pow(max(cs, 0.0), 700.0) * 0.35;
		// hue-preserving shoulder: the sky never clips, so it looks the same with and without glow
		float m = max(max(c.r, c.g), max(c.b, 0.001));
		if (m > 0.72) c *= (0.72 + 0.26 * (1.0 - exp((0.72 - m) / 0.26))) / m;
		c += sun_col * smoothstep(0.99990, 0.99996, cs) * 3.0;
	}
	COLOR = c;
}
