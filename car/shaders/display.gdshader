shader_type spatial;
// Live instrument cluster, drawn procedurally: rev bar with red zone, 7-segment speed and gear.
uniform float speed = 0.0;
uniform float rev = 0.12;
uniform float red = 0.86;
uniform int gear = 1;
const float ASPECT = 4.47;
const int SEG[10] = int[10](63, 6, 91, 79, 102, 109, 125, 7, 127, 111);
float box(vec2 p, vec2 c, vec2 h, float a) { vec2 d = abs(p - c) - h; return 1.0 - smoothstep(-a, a, max(d.x, d.y)); }
float digit(vec2 p, int bits, float a) {
	float w = 0.075; float s = 0.0;
	if ((bits & 1) != 0) s = max(s, box(p, vec2(0.0, 0.5), vec2(0.20, w * 0.7), a));
	if ((bits & 2) != 0) s = max(s, box(p, vec2(0.22, 0.25), vec2(w * 0.7, 0.21), a));
	if ((bits & 4) != 0) s = max(s, box(p, vec2(0.22, -0.25), vec2(w * 0.7, 0.21), a));
	if ((bits & 8) != 0) s = max(s, box(p, vec2(0.0, -0.5), vec2(0.20, w * 0.7), a));
	if ((bits & 16) != 0) s = max(s, box(p, vec2(-0.22, -0.25), vec2(w * 0.7, 0.21), a));
	if ((bits & 32) != 0) s = max(s, box(p, vec2(-0.22, 0.25), vec2(w * 0.7, 0.21), a));
	if ((bits & 64) != 0) s = max(s, box(p, vec2(0.0), vec2(0.20, w * 0.7), a));
	return s;
}
void fragment() {
	vec2 p = vec2((UV.x - 0.5) * ASPECT, UV.y - 0.5);
	float a = max(fwidth(p.y), 0.002);
	vec3 white = vec3(0.85, 0.93, 1.0);
	vec3 c = vec3(0.004, 0.006, 0.009);
	float x = (p.x + 1.32) / 2.64;
	float cell = fract(x * 48.0);
	float h = 0.035 + 0.075 * x * x;
	float in_bar = step(0.0, x) * step(x, 1.0) * box(vec2(0.0, p.y), vec2(0.0, 0.27 + h * 0.5), vec2(1.0, h), a) * smoothstep(0.08, 0.16, cell);
	vec3 bc = x > red ? vec3(1.0, 0.05, 0.03) : mix(vec3(0.05, 0.55, 1.0), white, smoothstep(0.3, 0.85, x));
	c += in_bar * bc * (x < rev ? 1.6 : 0.10);
	int sp = clamp(int(speed + 0.5), 0, 999);
	float sc = 1.9;
	vec2 q = (p - vec2(0.0, -0.13)) * sc;
	float t = 0.0;
	if (sp > 99) t += digit(q + vec2(0.72, 0.0), SEG[sp / 100], a * sc);
	if (sp > 9) t += digit(q, SEG[(sp / 10) % 10], a * sc);
	t += digit(q - vec2(0.72, 0.0), SEG[sp % 10], a * sc);
	c += t * white * 1.7;
	int gb = gear < 0 ? 80 : (gear == 0 ? 84 : SEG[clamp(gear, 0, 9)]);
	c += digit((p - vec2(1.35, -0.17)) * sc, gb, a * sc) * vec3(1.0, 0.45, 0.08) * 1.8;
	c += box(p, vec2(0.95, -0.17), vec2(0.006, 0.2), a) * white * 0.25 + box(p, vec2(-0.95, -0.17), vec2(0.006, 0.2), a) * white * 0.25;
	for (int i = 0; i < 6; i++) c += box(p, vec2(-1.62 + 0.09 * float(i), -0.30 + 0.035 * float(i)), vec2(0.03, 0.05 + 0.035 * float(i)), a) * vec3(0.1, 0.8, 0.5) * (i < 5 ? 0.9 : 0.15);
	ALBEDO = vec3(0.004);
	EMISSION = c;
	ROUGHNESS = 0.25;
	SPECULAR = 0.3;
}
