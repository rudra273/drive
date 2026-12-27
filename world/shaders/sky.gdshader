shader_type sky;
uniform sampler2D pano : filter_linear, repeat_enable;
uniform float rot = 0.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_col = vec3(1.0);
uniform vec3 horizon = vec3(0.5);
uniform float gain = 1.0;
// as in worlds/shaders/sky.gdshader: a band of haze over the horizon (1 / its height as sine of elevation) and the strength of the glow round the sun
uniform vec2 haze = vec2(0.0);
uniform vec3 dust_col = vec3(0.8);
uniform vec3 dust_sun = vec3(1.0);
#include "res://worlds/shaders/dust.gdshaderinc"
void sky() {
	vec3 d = EYEDIR; float el = asin(clamp(d.y, -1.0, 1.0));
	vec2 uv = vec2(fract(atan(d.x, -d.z) / TAU + rot), clamp((PI * 0.5 - max(el, 0.004)) / PI * 1024.0 / 576.0, 0.001, 0.998));
	vec3 c = pow(textureLod(pano, uv, 0.0).rgb * gain, vec3(0.4545)); // HDR source to display space
	c = max(mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 1.45), vec3(0.0)); // display-space gain flattens the blue
	c = mix(c, horizon, smoothstep(0.035, -0.004, el) * 0.75);
	c *= mix(1.0, 0.75, smoothstep(0.0, -0.25, el));
	if (haze.x > 0.0) {
		float cs = max(dot(d, sun_dir), 0.0); float g = cs * cs; g *= g;
		c = mix(c, dust_sun, haze.y * (0.35 * g * g + 0.45 * pow(cs, 40.0)));
		c = mix(c, dust_tone(d, sun_dir, dust_col, dust_sun), exp(-max(d.y - 0.004, 0.0) * haze.x));
	}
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
