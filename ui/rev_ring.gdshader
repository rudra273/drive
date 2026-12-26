shader_type canvas_item;
// Rev ring of the driving display. Only `rev` and `flash` change while driving, so nothing is redrawn.
uniform float half_size = 158.0;
uniform float radius = 122.0;
uniform float width = 13.0;
uniform float reach = 2.3038; // the ring runs from -reach to +reach, 0 = straight up
uniform float rev = 0.0;
uniform float red_from = 0.87;
uniform float flash = 0.0;
uniform vec3 accent : source_color = vec3(1.0, 0.76, 0.10);
uniform vec3 red : source_color = vec3(1.0, 0.29, 0.24);

vec4 over(vec4 d, vec4 s) {
	float a = s.a + d.a * (1.0 - s.a);
	return vec4((s.rgb * s.a + d.rgb * d.a * (1.0 - s.a)) / max(a, 0.001), a);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * half_size;
	float r = length(p);
	float px = max(fwidth(p.x), 0.3);
	float a = atan(p.x, -p.y);
	float t = (a + reach) / (2.0 * reach);
	float side = abs(r - radius) - width * 0.5;
	float band = smoothstep(px, -px, side) * smoothstep(px, -px, (abs(a) - reach) * radius);
	float lit = smoothstep(px, -px, (t - rev) * 2.0 * reach * radius) * step(0.002, rev);
	vec4 c = vec4(0.02, 0.031, 0.039, 0.70 * (1.0 - smoothstep(0.76, 1.0, r / half_size)));
	vec3 fill = mix(vec3(1.0), accent, smoothstep(0.40, 0.74, t));
	fill = mix(fill, red, max(step(red_from, t), flash));
	float glow = exp(-max(side, 0.0) / 6.0) * lit * smoothstep(8.0, 0.0, (abs(a) - reach) * radius);
	c = over(c, vec4(mix(accent, red, flash), 0.42 * glow));
	c = over(c, vec4(mix(vec3(1.0), red, step(red_from, t)), band * mix(0.22, 0.72, step(red_from, t))));
	c = over(c, vec4(fill, band * lit));
	float n = -reach + clamp(rev, 0.0, 1.0) * 2.0 * reach;
	vec2 d = vec2(sin(n), -cos(n));
	float along = dot(p, d);
	float mark = smoothstep(px, -px, abs(p.x * d.y - p.y * d.x) - 2.4) * smoothstep(px, -px, abs(along - radius + 5.0) - 16.0);
	COLOR = over(c, vec4(vec3(1.0), mark));
}
