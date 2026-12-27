// Shared by all world shaders: baked sun/tree shadow map + AO, simple sun lighting.
uniform sampler2D shadow_map : hint_default_white, filter_linear, repeat_disable;
uniform vec3 cam_pos = vec3(0.0);
uniform float rt_shadow = 0.0; // realtime shadow distance (0 = off)
// NOTE: the Compatibility pipeline shades in display (sRGB) space here: textures are not decoded, output is not
// encoded (tests/world_srgb_probe.gd). All colours below are display-space values; sunlit light sums to about 1.15.
const float MAP = 3072.0;
const float DET = 1.88; // 1 / display-space mean of the normalised detail layers
vec2 map_uv(vec3 w) { return w.xz / MAP + 0.5; }
// r: terrain sun visibility, g: tree shadow, b: AO. Tree shadow fades out where realtime shadows take over.
float baked_sun(vec3 s, float dist) { return s.r * mix(1.0, s.g, rt_shadow > 0.0 ? smoothstep(rt_shadow * 0.55, rt_shadow * 0.95, dist) : 1.0); }
float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
float hash12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
#include "air.gdshaderinc"
// spreads light over grazing ground, as the open worlds do: a low sun would leave it nearly black in display space
float lam(float x) { return sqrt(x); }
