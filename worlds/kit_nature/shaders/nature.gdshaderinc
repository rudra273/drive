// Nature kit, shared code. Display (sRGB) space like world/shaders: textures are not decoded, output is not encoded.
// The uniforms have the names of worlds/shaders/ow_common and lod.gdshaderinc, so the world can set them on these materials too.
uniform sampler2D light_map : hint_default_white, filter_linear, repeat_disable; // rgb: sun visibility day / golden / dusk, a: ambient occlusion
uniform vec4 sun_sel = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec3 cam_pos = vec3(0.0);   // camera, also used while drawing shadows
uniform float rt_shadow = 0.0;
uniform float lamps = 0.0;          // 0 day .. 1 night
uniform float lod_lo = 0.0;         // drawn from here
uniform float lod_hi = 0.0;         // to here, metres; 0 = no limit
uniform float lod_last = 0.0;       // 1: no further version follows, shrink away
vec2 map_uv(vec3 w) { return (w.xz + 1537.5) / 3072.0; }
float sun_of(vec3 l) { return dot(l, sun_sel.xyz) + sun_sel.w; }
float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
float h12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
// > 0 fading out, < 0 fading in, by the last 4 m before a limit; 0 = not drawn. Both versions use the same d, so one takes exactly the pixels the other drops.
float lod_fade(float d) {
	if (lod_hi > 0.0 && lod_last < 0.5 && d > lod_hi - 4.0) return clamp((lod_hi - d) / 4.0, 0.0, 1.0);
	if (lod_lo > 0.0 && d < lod_lo) return -clamp((d - lod_lo) / 4.0 + 1.0, 0.0, 1.0);
	return 1.0;
}
float lod_size(float d) { return lod_hi > 0.0 && lod_last > 0.5 ? 1.0 - smoothstep(lod_hi * 0.86, lod_hi, d) : 1.0; }
bool lod_drop(float f, vec2 px) { if (f >= 1.0 || f <= -1.0) return false; float g = ign(px); return f > 0.0 ? g > f : g <= 1.0 + f; }
// DUST: the low layer of dust or mist of worlds/shaders/ow_common.gdshaderinc, for worlds with info.dust. The world swaps in the *_dust shaders.
#ifdef DUST
#include "res://worlds/shaders/dust.gdshaderinc"
uniform vec4 dust_layer = vec4(0.0, 0.03, 0.0, 0.0); uniform vec3 dust_col = vec3(0.8); uniform vec3 dust_sun = vec3(1.0); uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
vec4 dust_fog(vec3 w) {
	vec3 d = w - cam_pos; float l = max(length(d), 0.01); float k = d.y * dust_layer.y; k = abs(k) < 0.01 ? 0.01 : clamp(k, -20.0, 20.0);
	float t = l * (dust_layer.w + dust_layer.x * exp(clamp((dust_layer.z - cam_pos.y) * dust_layer.y, -20.0, 1.0)) * (1.0 - exp(-k)) / k);
	return vec4(pow(dust_tone(d / l, to_sun, dust_col, dust_sun), vec3(2.2)), 1.0 - exp(-t));
}
#define LAM(x) sqrt(x)
#else
#define LAM(x) (x)
#endif
