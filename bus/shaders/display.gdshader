shader_type spatial;
// Live instruments: a speedometer and a rev counter with needles, the speed in figures, gear, air pressure and indicator arrows.
uniform float speed = 0.0;        // km/h
uniform float rev = 0.2;          // 0..1 of the scale
uniform float red = 0.86;
uniform int gear = 1;
uniform vec2 blink = vec2(0.0);
uniform float lamps = 0.0;
const float ASPECT = 2.65;
const float TOP = 120.0;
const int SEG[10] = int[10](63, 6, 91, 79, 102, 109, 125, 7, 127, 111);
float box(vec2 p, vec2 c, vec2 h, float a) { vec2 d = abs(p - c) - h; return 1.0 - smoothstep(-a, a, max(d.x, d.y)); }
float digit(vec2 p, int bits, float a) {
	float w = 0.085; float s = 0.0;
	if ((bits & 1) != 0) s = max(s, box(p, vec2(0.0, 0.5), vec2(0.20, w * 0.7), a));
	if ((bits & 2) != 0) s = max(s, box(p, vec2(0.22, 0.25), vec2(w * 0.7, 0.21), a));
	if ((bits & 4) != 0) s = max(s, box(p, vec2(0.22, -0.25), vec2(w * 0.7, 0.21), a));
	if ((bits & 8) != 0) s = max(s, box(p, vec2(0.0, -0.5), vec2(0.20, w * 0.7), a));
	if ((bits & 16) != 0) s = max(s, box(p, vec2(-0.22, -0.25), vec2(w * 0.7, 0.21), a));
	if ((bits & 32) != 0) s = max(s, box(p, vec2(-0.22, 0.25), vec2(w * 0.7, 0.21), a));
	if ((bits & 64) != 0) s = max(s, box(p, vec2(0.0), vec2(0.20, w * 0.7), a));
	return s;
}
float number(vec2 p, int n, float a) {      // centred
	int c = n > 99 ? 3 : (n > 9 ? 2 : 1);
	float o = float(c - 1) * 0.36;
	float t = digit(p - vec2(o, 0.0), SEG[n % 10], a);
	if (c > 1) t += digit(p - vec2(o - 0.72, 0.0), SEG[(n / 10) % 10], a);
	if (c > 2) t += digit(p - vec2(o - 1.44, 0.0), SEG[n / 100], a);
	return t;
}
// k 0..1 round a dial of 270 degrees
vec3 dial(vec2 p, float k, float ticks, float sub, float from_red, float a) {
	vec3 white = vec3(0.85, 0.92, 1.0);
	float r = length(p);
	float g = fract((3.92699 - atan(p.y, p.x)) / 6.28318) * 1.33333;       // 0 at lower left, clockwise
	float in_arc = step(g, 1.004);
	float w = r * 4.71239;
	vec3 c = vec3(0.010, 0.013, 0.018) * (1.0 - smoothstep(0.43 - a, 0.43 + a, r));
	c += white * 0.35 * (1.0 - smoothstep(0.003, 0.003 + a, abs(r - 0.435)));
	float m = abs(fract(g * ticks + 0.5) - 0.5) / ticks * w;
	float s = abs(fract(g * ticks * sub + 0.5) - 0.5) / (ticks * sub) * w;
	vec3 tc = g > from_red ? vec3(1.0, 0.08, 0.04) : white;
	c += tc * in_arc * (1.0 - smoothstep(0.006, 0.006 + a, m)) * box(vec2(r, 0.0), vec2(0.385, 0.0), vec2(0.030, 1.0), a);
	c += tc * 0.55 * in_arc * (1.0 - smoothstep(0.003, 0.003 + a, s)) * box(vec2(r, 0.0), vec2(0.400, 0.0), vec2(0.014, 1.0), a);
	c += vec3(0.05, 0.42, 1.0) * 0.7 * step(g, k) * (1.0 - smoothstep(0.007, 0.007 + a, abs(r - 0.425)));
	float an = 3.92699 - k * 4.71239;
	vec2 d = vec2(cos(an), sin(an));
	float al = dot(p, d);
	float ac = abs(dot(p, vec2(-d.y, d.x)));
	float needle = step(0.17, al) * step(al, 0.38) * (1.0 - smoothstep(0.009, 0.009 + a, ac + (al - 0.17) * 0.02));
	return mix(c, vec3(1.0, 0.22, 0.04) * 1.5, needle);
}
void fragment() {
	vec2 p = vec2((UV.x - 0.5) * ASPECT, UV.y - 0.5);
	float a = max(fwidth(p.y), 0.002);
	vec3 white = vec3(0.85, 0.93, 1.0);
	vec3 c = vec3(0.003, 0.004, 0.006);
	vec2 l = p + vec2(0.80, 0.0);
	vec2 r = p - vec2(0.80, 0.0);
	if (abs(l.x) < 0.46) {
		c += dial(l, clamp(speed / TOP, 0.0, 1.0), 6.0, 4.0, 2.0, a);
		c += number((l + vec2(0.0, 0.015)) * 4.6, clamp(int(speed + 0.5), 0, 199), a * 4.6) * white * 1.7;
	} else if (abs(r.x) < 0.46) {
		c += dial(r, clamp(rev, 0.0, 1.0), 6.0, 2.0, red, a);
		int gb = gear < 0 ? 80 : (gear == 0 ? 84 : SEG[clamp(gear, 0, 9)]);
		c += digit((r + vec2(0.0, 0.015)) * 4.2, gb, a * 4.2) * vec3(1.0, 0.55, 0.12) * 1.7;
	} else {
		// centre column: arrows, two air tanks, fuel, warning lamps
		for (int i = 0; i < 2; i++) {
			float s = i == 0 ? -1.0 : 1.0;
			vec2 q = vec2(p.x * s - 0.17, p.y - 0.34);
			float ar = box(q, vec2(-0.03, 0.0), vec2(0.035, 0.018), a) + step(abs(q.y), (0.075 - q.x) * 0.8) * step(0.005, q.x) * step(q.x, 0.075);
			c += min(ar, 1.0) * vec3(0.08, 1.0, 0.25) * mix(0.06, 1.8, i == 0 ? blink.x : blink.y);
		}
		for (int i = 0; i < 3; i++) {
			float y = 0.17 - 0.13 * float(i);
			float x = (p.x + 0.17) / 0.34;
			float cell = smoothstep(0.10, 0.18, fract(x * 12.0));
			float lv = i == 2 ? 0.72 : 0.88 - 0.05 * float(i);
			c += box(p, vec2(0.0, y), vec2(0.17, 0.020), a) * cell * (x < lv ? 1.0 : 0.10) * (i == 2 ? vec3(1.0, 0.65, 0.15) : vec3(0.12, 0.85, 0.60));
		}
		c += box(p, vec2(-0.11, -0.27), vec2(0.028, 0.022), a) * vec3(0.10, 0.45, 1.0) * mix(0.08, 1.6, lamps);
		c += box(p, vec2(0.0, -0.27), vec2(0.028, 0.022), a) * vec3(0.10, 0.9, 0.35) * mix(0.08, 1.4, lamps);
		c += box(p, vec2(0.11, -0.27), vec2(0.028, 0.022), a) * vec3(1.0, 0.1, 0.05) * 0.10;
	}
	ALBEDO = vec3(0.004);
	EMISSION = c;
	ROUGHNESS = 0.3;
	SPECULAR = 0.25;
}
