shader_type spatial;
// Every lamp in one draw. COLOR.g: kind / 10 (0 head, 1 tail, 2 reverse, 3 rally lamp), COLOR.b: 1 = behind a yellow cover. UV: across the lamp.
#include "res://car/shaders/dirt.gdshaderinc"
uniform float head = 0.0;
uniform float tail = 0.0;
uniform float brake = 0.0;
uniform float reverse = 0.0;
varying flat float kind;
varying flat float cover;
varying vec3 opos;
void vertex() { kind = floor(COLOR.g * 10.0 + 0.5); cover = COLOR.b; opos = VERTEX; }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = fwidth(UV.x) * 2.0 + 0.002;
	float nv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	vec3 col;
	vec3 em = vec3(0.0);
	float glint = 0.6;
	float rough = 0.10;
	if (kind < 0.5 || kind > 2.5) {
		// fluted glass over a bowl, with the bulb in the middle
		float flute = 0.5 + 0.5 * sin(p.x * 34.0);
		flute = mix(flute, 0.5, smoothstep(0.02, 0.09, a));
		float bowl = smoothstep(1.0, 0.25, r);
		vec2 v = p + (mat3(VIEW_MATRIX) * vec3(0.0)).xy;
		col = mix(vec3(0.10, 0.11, 0.12), vec3(0.42, 0.44, 0.46), bowl * (0.45 + 0.55 * flute));
		float bulb = 1.0 - smoothstep(0.16, 0.16 + a + 0.05, length(v * vec2(1.0, 1.2)));
		col = mix(col, vec3(0.75, 0.72, 0.62), bulb);
		em = vec3(1.0, 0.86, 0.62) * head * (0.9 + 3.6 * bowl * bowl * (0.75 + 0.25 * flute) + 6.0 * bulb);
		if (kind > 2.5 && cover > 0.5) {      // canvas cover with a cross of tape
			col = vec3(0.62, 0.33, 0.015);
			float tape = max(1.0 - smoothstep(0.09, 0.09 + a, abs(p.x - p.y) * 0.707), 1.0 - smoothstep(0.09, 0.09 + a, abs(p.x + p.y) * 0.707));
			col = mix(col, vec3(0.02), tape);
			rough = 0.75;
			glint = 0.2;
			em = vec3(1.0, 0.45, 0.02) * head * (1.0 - tape) * 0.5;
		}
	} else if (kind < 1.5) {
		// ribbed red glass: three cells side by side
		float cell = abs(fract(UV.x * 3.0) - 0.5) * 2.0;
		float gap = smoothstep(0.90, 0.96, cell) * step(0.17, UV.x) * step(UV.x, 0.84);
		float rib = 0.5 + 0.5 * sin(UV.y * 44.0);
		rib = mix(rib, 0.5, smoothstep(0.01, 0.05, a));
		float glow = (1.0 - cell * cell * 0.75) * (0.75 + 0.25 * rib);
		col = mix(vec3(0.42, 0.010, 0.008) * (0.55 + 0.6 * rib), vec3(0.01), gap);
		em = vec3(1.0, 0.018, 0.006) * (1.0 - gap) * (0.05 + glow * (tail * 0.70 + brake * 1.25) + 0.06 * brake);
	} else {
		col = vec3(0.36, 0.36, 0.34);
		em = vec3(1.0, 0.95, 0.85) * reverse * 2.4;
	}
	bool red = kind > 0.5 && kind < 1.5;
	if (red) { glint = 0.15; rough = 0.22; }
	vec2 dust = dirt_cover(red ? 0.25 : 0.55, opos, 0.0) * vec2(red ? 0.45 : 0.65, 1.0);
	ALBEDO = mix(col, dirt_col * dust.y, dust.x);
	EMISSION = em * (0.5 + 0.5 * nv) * (1.0 - 0.45 * dust.x);
	ROUGHNESS = mix(rough, 0.9, dust.x);
	SPECULAR = glint * (1.0 - 0.8 * dust.x);
}
