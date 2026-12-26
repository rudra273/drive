shader_type sky;
uniform sampler2D pano : filter_linear, repeat_enable; uniform float rot = 0.0; uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0); uniform vec3 sun_col = vec3(1.0); uniform vec3 horizon = vec3(0.5); uniform float gain = 1.0;
uniform float night = 0.0; uniform vec3 night_zenith = vec3(0.020, 0.032, 0.075); uniform vec3 night_glow = vec3(0.13, 0.115, 0.13);
float h3(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
void sky() {
	vec3 d = EYEDIR; float el = asin(clamp(d.y, -1.0, 1.0)); vec3 c;
	if (night > 0.5) {
		c = mix(night_glow, night_zenith, pow(clamp(el / 0.9, 0.0, 1.0), 0.45)); c = mix(c, horizon, smoothstep(0.05, -0.01, el) * 0.8);
		if (!AT_CUBEMAP_PASS) {
			vec3 q = d * 190.0; vec3 i = floor(q); float r = h3(i); float s = smoothstep(0.9965, 1.0, r) * smoothstep(0.45, 0.05, length(fract(q) - 0.5)); c += vec3(0.85, 0.9, 1.0) * s * 1.1 * smoothstep(0.06, 0.45, el);
			float cs = dot(d, sun_dir); c += sun_col * (smoothstep(0.99985, 0.99990, cs) * 0.9 + pow(max(cs, 0.0), 900.0) * 0.18 + pow(max(cs, 0.0), 40.0) * 0.05);
		}
	} else {
		vec2 uv = vec2(fract(atan(d.x, -d.z) / TAU + rot), clamp((PI * 0.5 - max(el, 0.004)) / PI * 1024.0 / 576.0, 0.001, 0.998)); c = pow(textureLod(pano, uv, 0.0).rgb * gain, vec3(0.4545));
		c = max(mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 1.45), vec3(0.0)); c = mix(c, horizon, smoothstep(0.035, -0.004, el) * 0.75); c *= mix(1.0, 0.75, smoothstep(0.0, -0.25, el));
		if (!AT_CUBEMAP_PASS) { float cs = dot(d, sun_dir); c += sun_col * pow(max(cs, 0.0), 700.0) * 0.35; float m = max(max(c.r, c.g), max(c.b, 0.001)); if (m > 0.72) c *= (0.72 + 0.26 * (1.0 - exp((0.72 - m) / 0.26))) / m; c += sun_col * smoothstep(0.99990, 0.99996, cs) * 3.0; }
	}
	COLOR = c;
}
