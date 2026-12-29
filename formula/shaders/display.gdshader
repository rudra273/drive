shader_type spatial;
// Screen on the steering wheel: shift lights along the top, big gear in the middle, speed on the left, revs on the right. Same uniforms as the car's.
uniform float speed = 0.0;
uniform float rev = 0.12;
uniform int gear = 1;
const int SEG[10] = int[10](63, 6, 91, 79, 102, 109, 125, 7, 127, 111);
float box(vec2 p, vec2 c, vec2 h, float a) { vec2 d = abs(p - c) - h; return 1.0 - smoothstep(-a, a, max(d.x, d.y)); }
float digit(vec2 p, int bits, float a) {
	float w = 0.075; float s = 0.0;
	if ((bits & 1) != 0) s = max(s, box(p, vec2(0.0, 0.5), vec2(0.22, w), a));
	if ((bits & 2) != 0) s = max(s, box(p, vec2(0.24, 0.25), vec2(w, 0.25), a));
	if ((bits & 4) != 0) s = max(s, box(p, vec2(0.24, -0.25), vec2(w, 0.25), a));
	if ((bits & 8) != 0) s = max(s, box(p, vec2(0.0, -0.5), vec2(0.22, w), a));
	if ((bits & 16) != 0) s = max(s, box(p, vec2(-0.24, -0.25), vec2(w, 0.25), a));
	if ((bits & 32) != 0) s = max(s, box(p, vec2(-0.24, 0.25), vec2(w, 0.25), a));
	if ((bits & 64) != 0) s = max(s, box(p, vec2(0.0), vec2(0.22, w), a));
	return s;
}
void fragment() {
	vec2 p = vec2((UV.x - 0.5) * 2.17, UV.y - 0.5);
	float a = max(fwidth(p.y), 0.002);
	vec3 white = vec3(0.85, 0.93, 1.0);
	vec3 c = vec3(0.004, 0.006, 0.009);
	// 15 shift lights: green, red, blue; all flash at the limiter
	float x = (p.x + 1.02) / 2.04 * 15.0;
	float i = floor(x);
	float lamp = 1.0 - smoothstep(0.36 - a * 4.0, 0.36 + a * 4.0, length(vec2(fract(x) - 0.5, (p.y - 0.385) * 7.35)));
	vec3 lc = i < 5.0 ? vec3(0.05, 1.0, 0.15) : i < 10.0 ? vec3(1.0, 0.05, 0.03) : vec3(0.15, 0.25, 1.0);
	float lit = step((i + 0.5) / 15.0, (rev - 0.62) / 0.33);
	if (rev > 0.965) lit *= step(0.5, fract(TIME * 9.0));
	c += lamp * lc * (0.05 + 2.2 * lit) * step(0.0, i) * step(i, 14.0);
	// gear
	int gb = gear < 0 ? 80 : (gear == 0 ? 84 : SEG[clamp(gear, 0, 9)]);
	c += digit((p - vec2(0.0, -0.09)) * 1.75, gb, a * 1.75) * vec3(1.0, 0.85, 0.12) * 1.6;
	// speed
	int sp = clamp(int(speed + 0.5), 0, 999);
	float t = 0.0;
	vec2 q = (p - vec2(-0.70, -0.02)) * 3.6;
	if (sp > 99) t += digit(q + vec2(0.80, 0.0), SEG[sp / 100], a * 3.6);
	if (sp > 9) t += digit(q, SEG[(sp / 10) % 10], a * 3.6);
	t += digit(q - vec2(0.80, 0.0), SEG[sp % 10], a * 3.6);
	c += t * white * 1.4;
	// revs as a bar, and quiet fields around
	float r = (p.x - 0.42) / 0.56;
	c += box(p, vec2(0.70, 0.05), vec2(0.28, 0.055), a) * (r < rev ? mix(vec3(0.1, 0.8, 0.5), vec3(1.0, 0.2, 0.05), smoothstep(0.7, 0.95, r)) * 1.3 : vec3(0.05));
	c += box(p, vec2(0.70, -0.20), vec2(0.28, 0.075), a) * vec3(0.02, 0.10, 0.22) + box(p, vec2(-0.70, -0.32), vec2(0.28, 0.055), a) * vec3(0.16, 0.02, 0.10);
	c += (box(p, vec2(-0.34, -0.09), vec2(0.004, 0.34), a) + box(p, vec2(0.34, -0.09), vec2(0.004, 0.34), a)) * white * 0.2;
	ALBEDO = vec3(0.004);
	EMISSION = c;
	ROUGHNESS = 0.25;
	SPECULAR = 0.3;
}
