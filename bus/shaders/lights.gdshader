shader_type spatial;
// Every lamp and the destination boards in one draw. COLOR.g * 10 = kind: 0 headlight, 1 rear cluster, 2 front indicator, 3 side marker,
// 4 destination board, 5 high brake light, 6 fog lamp, 7 reflector. COLOR.b: 0 left, 1 right. UV: along, up the lamp.
uniform float drl = 1.0;
uniform float head = 0.0;
uniform float tail = 0.0;
uniform float brake = 0.0;
uniform float reverse = 0.0;
uniform vec2 blink = vec2(0.0);          // left, right
uniform float board_row = 0.0;
uniform float board_rows = 16.0;
uniform float board_power = 2.2;
uniform sampler2D board : hint_default_black, filter_linear_mipmap, repeat_disable;
varying flat float kind;
varying flat float side;
void vertex() { kind = floor(COLOR.g * 10.0 + 0.5); side = COLOR.b; }
float band(float x, float c, float w, float a) { return 1.0 - smoothstep(w - a, w + a, abs(x - c)); }
void fragment() {
	vec2 a = max(fwidth(UV), vec2(0.0005));
	float u = UV.x;
	float v = UV.y;
	float nv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	vec3 col = vec3(0.012);
	vec3 em = vec3(0.0);
	float flash = mix(blink.x, blink.y, side);
	vec3 amber = vec3(1.0, 0.30, 0.01);
	if (kind < 0.5) {
		float line = band(v, 0.90, 0.085, a.y);
		float seg = 0.8 + 0.2 * band(fract(u * 18.0), 0.5, 0.42, a.x * 18.0);
		float cu = u * 5.2 - 0.35;
		float cell = floor(cu);
		vec2 q = vec2((fract(cu) - 0.5) * 2.0, (v - 0.42) * 2.3);
		float on = step(0.0, cell) * step(cell, 3.0);
		float d = length(q);
		float aa = max(a.x * 10.4, a.y * 2.3);
		float lens = on * (1.0 - smoothstep(0.70 - aa, 0.70 + aa, d));
		float ring = on * (1.0 - smoothstep(0.08, 0.08 + aa, abs(d - 0.80)));
		col = mix(vec3(0.025), vec3(0.22, 0.24, 0.27), ring) + lens * vec3(0.07, 0.08, 0.10) * (1.2 - d);
		em = vec3(0.86, 0.93, 1.0) * (line * seg * (drl * 3.0 + head * 1.5) + lens * head * 6.0 * (1.15 - d) + head * 0.30);
	} else if (kind < 1.5) {
		float frame = band(u, 0.5, 0.40, a.x);
		float seg = 0.65 + 0.35 * band(fract(v * 26.0), 0.5, 0.36, a.y * 26.0);
		float red = smoothstep(0.42 - a.y, 0.42 + a.y, v) * band(v, 0.70, 0.27, a.y);
		float amb = band(v, 0.315, 0.095, a.y);
		float wht = band(v, 0.115, 0.095, a.y);
		float edge = red * (1.0 - band(u, 0.5, 0.29, a.x));               // glowing outline round the red field
		col = red * vec3(0.20, 0.004, 0.006) + amb * vec3(0.30, 0.09, 0.01) + wht * vec3(0.32);
		col = mix(vec3(0.02), col, frame);
		em = frame * (vec3(1.0, 0.0, 0.0) * (red * seg * (0.06 + tail * 0.35 + brake * 1.5) + edge * (0.35 + tail * 1.4)) + amber * amb * seg * flash * 3.4 + vec3(1.0, 0.97, 0.9) * wht * seg * reverse * 3.0);
	} else if (kind < 3.5) {
		float seg = 0.6 + 0.4 * band(fract(u * 12.0), 0.5, 0.36, a.x * 12.0);
		col = vec3(0.34, 0.12, 0.015);
		em = amber * (flash * seg * 3.4 + (kind > 2.5 ? head * 0.7 : 0.0));
	} else if (kind < 4.5) {
		vec2 cell = UV * vec2(128.0, 16.0);
		vec2 px = a * vec2(128.0, 16.0);
		vec2 g = (floor(cell) + 0.5) / vec2(128.0, 16.0);
		float far = smoothstep(0.35, 0.9, max(px.x, px.y));
		vec2 at = mix(g, UV, far);
		float row = (board_row + 1.0 - clamp(at.y, 0.02, 0.98)) / board_rows;
		float lit = textureLod(board, vec2(at.x, row), far * clamp(log2(max(px.x, 1.0)), 0.0, 2.0)).r;
		float d = length(fract(cell) - 0.5);
		float dots = mix(1.0 - smoothstep(0.34 - px.x * 0.5, 0.42 + px.x * 0.5, d), 0.62, far);
		col = vec3(0.010, 0.009, 0.008) + vec3(0.02) * dots;
		em = vec3(1.0, 0.42, 0.04) * lit * dots * board_power;
	} else if (kind < 5.5) {
		col = vec3(0.14, 0.004, 0.006);
		em = vec3(1.0, 0.0, 0.0) * brake * 2.0;
	} else if (kind < 6.5) {
		float d = length((UV - 0.5) * vec2(3.4, 2.0));
		float aa = max(a.x * 3.4, a.y * 2.0);
		float lens = 1.0 - smoothstep(0.72 - aa, 0.72 + aa, d);
		col = mix(vec3(0.02), vec3(0.20, 0.22, 0.25) * (1.25 - d), lens);
		em = vec3(1.0, 0.95, 0.85) * lens * head * 4.0 * (1.1 - d);
	} else {
		col = vec3(0.35, 0.01, 0.012);
	}
	ALBEDO = col;
	EMISSION = em * (0.6 + 0.4 * nv);
	ROUGHNESS = 0.07;
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
