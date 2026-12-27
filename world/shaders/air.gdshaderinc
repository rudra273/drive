// Sea haze in the same air as the open worlds: thickest at sea level, warmer towards the sun. Replaces the engine's even fog.
#include "res://worlds/shaders/dust.gdshaderinc"
uniform vec4 dust_layer = vec4(0.0, 0.03, 0.0, 0.0); // density at sea level, 1 / layer height, sea level, density at any height
uniform vec3 dust_col = vec3(0.8);
uniform vec3 dust_sun = vec3(1.0);
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
vec4 air_fog(vec3 w, vec3 cam) {
	vec3 d = w - cam; float l = max(length(d), 0.01); float k = d.y * dust_layer.y; k = abs(k) < 0.01 ? 0.01 : clamp(k, -20.0, 20.0);
	float t = l * (dust_layer.w + dust_layer.x * exp(clamp((dust_layer.z - cam.y) * dust_layer.y, -20.0, 1.0)) * (1.0 - exp(-k)) / k);
	return vec4(pow(dust_tone(d / l, to_sun, dust_col, dust_sun), vec3(2.2)), 1.0 - exp(-t)); // FOG is encoded on output
}
