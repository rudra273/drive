shader_type spatial;
// People at the bus stops, all in one draw. INSTANCE_CUSTOM: step (rad), how much they walk 0..1, number of the look, height above the ground in a step.
#include "res://worlds/kit_city/shaders/kit.gdshaderinc"
const vec3 SKIN[5] = { vec3(0.76, 0.57, 0.45), vec3(0.56, 0.38, 0.27), vec3(0.42, 0.27, 0.18), vec3(0.83, 0.66, 0.54), vec3(0.65, 0.46, 0.33) };
const vec3 SHIRT[8] = { vec3(0.55, 0.16, 0.13), vec3(0.16, 0.30, 0.47), vec3(0.72, 0.70, 0.64), vec3(0.75, 0.55, 0.16), vec3(0.20, 0.38, 0.27), vec3(0.35, 0.22, 0.40), vec3(0.16, 0.17, 0.20), vec3(0.62, 0.40, 0.32) };
const vec3 TROUSERS[5] = { vec3(0.13, 0.17, 0.28), vec3(0.11, 0.11, 0.12), vec3(0.42, 0.36, 0.27), vec3(0.25, 0.26, 0.28), vec3(0.22, 0.28, 0.38) };
const vec3 HAIR[4] = { vec3(0.07, 0.055, 0.05), vec3(0.17, 0.10, 0.06), vec3(0.38, 0.37, 0.36), vec3(0.30, 0.19, 0.09) };
varying vec3 v_c;
varying vec3 v_w;
void vertex() {
	int look = int(INSTANCE_CUSTOM.z + 0.5);
	float k = UV2.x;
	v_c = k < 1.5 ? SKIN[look % 5] : k < 2.5 ? SHIRT[(look * 3 + look / 5) % 8] : k < 3.5 ? TROUSERS[(look * 2 + look / 3) % 5] : k < 4.5 ? HAIR[(look + look / 4) % 4] : vec3(0.09, 0.08, 0.075);
	// limbs swing about their joint; standing people only shift their weight a little
	float a = UV.y * sin(INSTANCE_CUSTOM.x) * INSTANCE_CUSTOM.y;
	vec3 p = VERTEX - vec3(0.0, UV.x, 0.0);
	mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
	if (UV.x > 0.0) { p.yz = r * p.yz; NORMAL.yz = r * NORMAL.yz; }
	VERTEX = p + vec3(0.0, UV.x + abs(cos(INSTANCE_CUSTOM.x)) * 0.03 * INSTANCE_CUSTOM.y, 0.0);
	VERTEX.x += (1.0 - INSTANCE_CUSTOM.y) * sin(TIME * 0.7 + INSTANCE_CUSTOM.z * 1.7) * 0.02 * VERTEX.y;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	ALBEDO = v_c; EMISSION = v_c * lamps * (night_amb * 3.0 + lamp_col * 0.35); ROUGHNESS = 0.9; SPECULAR = 0.1; FOG = kit_fog(v_w, CAMERA_POSITION_WORLD);
}
void light() { DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT) * 0.85 + 0.15, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI; }
