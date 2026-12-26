shader_type spatial;
// Live colour dash, drawn procedurally: rev band across the top, big speed, gear on the right.
uniform float speed = 0.0;
uniform float rev = 0.12;
uniform float red = 0.90;
uniform int gear = 1;
uniform float power = 1.0;
const float ASPECT = 1.884;
const int SEG[10] = int[10](63, 6, 91, 79, 102, 109, 125, 7, 127, 111);
float box(vec2 p, vec2 c, vec2 h, float a) { vec2 d = abs(p - c) - h; return 1.0 - smoothstep(-a, a, max(d.x, d.y)); }
float digit(vec2 p, int bits, float a) {
	float w = 0.085;
	p.x -= p.y * 0.10;
	float s = 0.0;
	if ((bits & 1) != 0) s = max(s, box(p, vec2(0.0, 0.5), vec2(0.22, w * 0.7), a));
	if ((bits & 2) != 0) s = max(s, box(p, vec2(0.24, 0.25), vec2(w * 0.7, 0.21), a));
	if ((bits & 4) != 0) s = max(s, box(p, vec2(0.24, -0.25), vec2(w * 0.7, 0.21), a));
	if ((bits & 8) != 0) s = max(s, box(p, vec2(0.0, -0.5), vec2(0.22, w * 0.7), a));
	if ((bits & 16) != 0) s = max(s, box(p, vec2(-0.24, -0.25), vec2(w * 0.7, 0.21), a));
	if ((bits & 32) != 0) s = max(s, box(p, vec2(-0.24, 0.25), vec2(w * 0.7, 0.21), a));
	if ((bits & 64) != 0) s = max(s, box(p, vec2(0.0), vec2(0.22, w * 0.7), a));
	return s;
}
void fragment() {
	vec2 p = vec2((UV.x - 0.5) * ASPECT, UV.y - 0.5);
	float a = max(fwidth(p.y), 0.002);
	vec3 white = vec3(0.85, 0.93, 1.0);
	vec3 c = vec3(0.005, 0.008, 0.014) * (1.0 + 2.0 * UV.y);
	float x = (p.x + 0.86) / 1.72;
	float top = 0.30 + 0.12 * smoothstep(0.0, 0.5, x);
	float band = step(0.0, x) * step(x, 1.0) * smoothstep(0.20 - a, 0.20 + a, p.y) * (1.0 - smoothstep(top - a, top + a, p.y));
	float gap = smoothstep(0.06, 0.06 + a * 14.0, fract(x * 20.0));
	vec3 bc = x > red ? vec3(1.0, 0.05, 0.03) : mix(vec3(0.05, 0.55, 1.0), white, smoothstep(0.3, 0.85, x));
	c += band * gap * bc * (x < rev ? 1.5 : 0.09);
	int sp = clamp(int(speed + 0.5), 0, 999);
	float sc = 2.35;
	vec2 q = (p - vec2(-0.16, -0.10)) * sc;
	float t = digit(q - vec2(0.72, 0.0), SEG[sp % 10], a * sc);
	if (sp > 9) t += digit(q, SEG[(sp / 10) % 10], a * sc);
	if (sp > 99) t += digit(q + vec2(0.72, 0.0), SEG[sp / 100], a * sc);
	c += t * white * 1.6;
	int gb = gear < 0 ? 80 : (gear == 0 ? 84 : SEG[clamp(gear, 0, 9)]);
	c += digit((p - vec2(0.68, -0.10)) * sc * 1.05, gb, a * sc) * vec3(1.0, 0.45, 0.08) * 1.7;
	c += box(p, vec2(0.46, -0.12), vec2(0.005, 0.24), a) * white * 0.25;
	c += box(p, vec2(-0.02, -0.42), vec2(0.40, 0.008), a) * vec3(0.05, 0.55, 1.0) * 0.5;
	ALBEDO = vec3(0.004);
	EMISSION = c * power;
	ROUGHNESS = 0.22;
	SPECULAR = 0.3;
}
