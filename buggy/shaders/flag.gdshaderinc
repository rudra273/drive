// The torn flag and its whip pole. BuggyVisual and BuggyRival feed in the wind; nothing is computed per vertex in script.
uniform float wind = 0.15;        // 0 calm .. 1 flat out
uniform float wave = 0.0;         // phase, advanced faster at speed
uniform vec3 pole = vec3(-0.60, 1.24, 1.90);   // foot of the pole, body space
uniform float pole_h = 1.72;
const float CLOTH = 0.86;

vec3 pole_bend(float y) {         // how far the pole leans at height y
	float t = clamp((y - pole.y) / pole_h, 0.0, 1.0);
	t *= t;
	return vec3(sin(wave * 0.31) * 0.035 * (0.4 + wind), -0.10 * wind * wind, 0.34 * wind + 0.03 * sin(wave * 0.47)) * t;
}

// cloth: x along 0..1. Moves the vertex and turns its normal.
void flag_vertex(inout vec3 v, inout vec3 n, float cloth, float along, float strip) {
	float y = v.y;
	if (cloth < 0.5) { v += pole_bend(y); return; }
	float side = sign(n.x);
	float x = along * CLOTH;
	float fall = mix(1.30, 0.10, smoothstep(0.0, 0.55, wind)) + 0.06 * sin(wave * 0.6);
	float loose = smoothstep(0.50, 1.0, along);      // only the free end parts into strips
	float yaw = -0.85 + 0.35 * sin(wave * 0.21) + 0.12 * sin(wave * 0.57);      // cross wind: never quite edge-on from behind
	vec3 dir = vec3(sin(yaw) * cos(fall), -sin(fall), cos(yaw) * cos(fall));
	vec3 across = vec3(cos(yaw), 0.0, -sin(yaw));
	float k = mix(4.5, 9.5, wind);
	float amp = mix(0.10, 0.085, wind) * along * (1.0 + 0.35 * strip * loose);
	float ph = k * x - wave * 1.25 + strip * 0.55 * loose + y * 2.2;
	float gather = mix(0.35, 1.0, smoothstep(0.0, 0.4, wind));      // hanging cloth folds up
	v = vec3(pole.x, y, pole.z) + pole_bend(y) + dir * x * (1.0 - 0.10 * along);
	v += across * (sin(ph) + sin(ph * 2.3 + 1.0) * 0.25) * amp;
	v.y += cos(ph * 0.7) * amp * 0.35 - 0.10 * along * along * (1.0 - 0.5 * wind) * (0.6 + 0.8 * strip);
	v.z += (1.0 - gather) * sin(y * 24.0) * 0.03 * along;
	float slope = (cos(ph) + 0.55 * cos(ph * 2.3 + 1.0)) * amp * k;
	n = normalize(across - dir * slope - vec3(0.0, 0.25 * slope, 0.0)) * side;
}

vec3 cloth_color(float along, float up, vec3 tint, float grain) {
	vec3 c = tint * (0.70 + 0.5 * grain) * mix(1.0, 0.72, along);
	float band = smoothstep(0.035, 0.055, abs(up - 0.5));      // a pale stripe through the middle, dirty at the free end
	return mix(vec3(0.42, 0.36, 0.28) * (0.7 + 0.5 * grain), c, band);
}
