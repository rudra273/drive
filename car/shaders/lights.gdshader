shader_type spatial;
// Every lamp in one draw. COLOR.g: 0 headlight, 0.5 tail/brake, 1 outer rear (reverse). UV: along, across the lamp.
uniform float drl = 1.0;
uniform float head = 0.0;
uniform float tail = 0.0;
uniform float brake = 0.0;
uniform float reverse = 0.0;
varying float ch;
void vertex() { ch = COLOR.g; }
float band(float x, float c, float w, float a) { return 1.0 - smoothstep(w - a, w + a, abs(x - c)); }
void fragment() {
	vec2 a = max(fwidth(UV), vec2(0.0005));
	float u = UV.x;
	float v = UV.y;
	float nv = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	vec3 col = vec3(0.012);
	vec3 em = vec3(0.0);
	if (ch < 0.25) {
		float line = band(v, 0.86, 0.10, a.y);                                  // LED blade along the top edge
		float seg = 0.75 + 0.25 * band(fract(u * 14.0), 0.5, 0.42, a.x * 14.0);
		float cu = u * 5.0 - 0.6;
		float cell = floor(cu);
		vec2 q = vec2((fract(cu) - 0.5) * 2.0, (v - 0.40) * 2.1);
		float on = step(0.0, cell) * step(cell, 3.0);
		float d = length(q);
		float aa = max(a.x * 10.0, a.y * 2.1);
		float lens = on * (1.0 - smoothstep(0.72 - aa, 0.72 + aa, d));        // four projector lenses
		float ring = on * (1.0 - smoothstep(0.09, 0.09 + aa, abs(d - 0.80)));
		col = mix(vec3(0.02), vec3(0.16, 0.18, 0.21), ring) + lens * vec3(0.05, 0.06, 0.08) * (1.2 - d);
		em = vec3(0.86, 0.93, 1.0) * (line * seg * (drl * 9.0 + head * 1.5) + lens * head * 6.0 * (1.15 - d) + head * 0.35);
	} else if (ch < 0.75) {
		float line = band(v, 0.5, 0.17, a.y) * band(u, 0.5, 0.46, a.x);
		float seg = 0.6 + 0.4 * band(fract(u * 22.0), 0.5, 0.36, a.x * 22.0);
		col = vec3(0.16, 0.004, 0.006);
		em = vec3(1.0, 0.0, 0.0) * (line * (0.65 + tail * 0.35 + brake * 0.5) + brake * seg * 0.55 + tail * 0.12);
	} else {
		float seg = 0.5 + 0.5 * band(fract(u * 9.0), 0.5, 0.36, a.x * 9.0);
		col = mix(vec3(0.10, 0.003, 0.004), vec3(0.5), reverse * 0.5);
		em = vec3(1.0, 0.02, 0.012) * tail * 0.5 + vec3(1.0, 0.97, 0.9) * reverse * seg * 3.0;
	}
	ALBEDO = col;
	EMISSION = em * (0.55 + 0.45 * nv);
	ROUGHNESS = 0.06;
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
