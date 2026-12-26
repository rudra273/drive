// Shared by every open-world shader. Colours are display-space: the Compatibility pipeline neither decodes textures
// nor encodes the output here (tests/world_srgb_probe.gd), so sunlit light sums to about 1.15.
uniform sampler2D light_map : hint_default_white, filter_linear, repeat_disable; // rgb: sun visibility day / golden / dusk, a: ambient occlusion
uniform sampler2D pool_map : hint_default_black, filter_linear, repeat_disable;  // baked street-lamp light
uniform vec4 sun_sel = vec4(1.0, 0.0, 0.0, 0.0); // which channel holds the current sun, w = constant (overcast)
uniform vec3 cam_pos = vec3(0.0);
uniform float rt_shadow = 0.0; // realtime shadow distance (0 = off)
uniform float lamps = 0.0;     // night light strength, 0 by day
const float DET = 1.88;        // 1 / display-space mean of the normalised detail layers
vec2 map_uv(vec3 w) { return (w.xz + 1537.5) / 3072.0; }
float sun_of(vec3 l) { return dot(l, sun_sel.xyz) + sun_sel.w; }
float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
float hash12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
