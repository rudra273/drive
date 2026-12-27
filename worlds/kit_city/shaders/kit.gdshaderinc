// City kit, shared code. Display (sRGB) space like world/shaders: textures are not decoded, output is not encoded.
uniform float lamps = 0.0;                                   // 0 day .. 1 night
uniform vec3 lamp_col = vec3(1.0, 0.76, 0.50);               // street lamps on walls and poles
uniform vec3 sky_top = vec3(0.30, 0.50, 0.78);               // fake reflections
uniform vec3 sky_hor = vec3(0.72, 0.80, 0.88);
uniform vec3 night_amb = vec3(0.092, 0.097, 0.134);           // city glow that reaches every wall at night
// the low haze of the open worlds (worlds/shaders/ow_common.gdshaderinc); without a world its density is 0
#include "res://worlds/shaders/dust.gdshaderinc"
uniform vec4 dust_layer = vec4(0.0, 0.03, 0.0, 0.0);
uniform vec3 dust_col = vec3(0.8);
uniform vec3 dust_sun = vec3(1.0);
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
vec4 kit_fog(vec3 w, vec3 cam) {
	vec3 d = w - cam; float l = max(length(d), 0.01); float k = d.y * dust_layer.y; k = abs(k) < 0.01 ? 0.01 : clamp(k, -20.0, 20.0);
	float t = l * (dust_layer.w + dust_layer.x * exp(clamp((dust_layer.z - cam.y) * dust_layer.y, -20.0, 1.0)) * (1.0 - exp(-k)) / k);
	return vec4(pow(dust_tone(d / l, to_sun, dust_col, dust_sun), vec3(2.2)), 1.0 - exp(-t));
}
float h12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
// light of the street lamps at a height above the pavement, with soft pools along the street
float lamp_wall(float h, vec3 w) { return exp(-max(h - 1.5, 0.0) * 0.11) * (0.70 + 0.30 * sin(w.x * 0.224) * sin(w.z * 0.224 + 1.0)); }
