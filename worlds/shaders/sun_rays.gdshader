shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// High only: a few wide, soft shafts of lit dust standing in the world between the camera and a low sun. No depth or screen reads.
// The mesh is 6 quads: UV across and along a shaft, UV2.x its number. One draw call.
#include "ow_common.gdshaderinc"
uniform vec3 to_sun = vec3(0.0, 0.2, -1.0); uniform vec3 dust_sun = vec3(1.0); uniform float strength = 0.0; uniform float ground_y = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying float v_a; varying vec2 v_q;
void vertex() {
	vec3 f = normalize(vec3(to_sun.x, 0.0, to_sun.z)); vec3 r = vec3(-f.z, 0.0, f.x); float k = UV2.x;
	// fixed places in the world, 34 m apart to the side and 46 m deep; each fades out long before it changes place
	float side = floor(dot(cam_pos, r) / 34.0 + mod(k, 3.0) - 0.5); float deep = floor(dot(cam_pos, f) / 46.0 + 1.0 + floor(k / 3.0)); float h = hash12(vec2(side, deep) + 7.3);
	vec3 o = r * (side + 0.2 + 0.6 * h) * 34.0 + f * (deep + 0.5) * 46.0; o.y = ground_y; vec3 d = o - cam_pos; float along = dot(d, f); float off = abs(dot(d, r));
	vec3 mid = o + to_sun * mix(-10.0, 95.0, UV.y); vec3 w = normalize(cross(to_sun, mid - cam_pos)); vec3 p = mid + w * (UV.x - 0.5) * mix(7.0, 15.0, h);
	v_a = strength * mix(0.5, 1.0, fract(h * 7.0)) * smoothstep(14.0, 38.0, along) * (1.0 - smoothstep(88.0, 112.0, along)) * (1.0 - smoothstep(26.0, 48.0, off)) * sun_of(textureLod(light_map, map_uv(o), 0.0).rgb);
	v_q = UV; VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
}
void fragment() {
	float x = v_q.x * 2.0 - 1.0; float s = (1.0 - x * x); s *= s; float n = texture(noise_tex, vec2(v_q.x * 0.21 + v_a, v_q.y * 0.035)).a;
	ALBEDO = dust_sun * v_a * s * smoothstep(0.0, 0.22, v_q.y) * smoothstep(1.0, 0.45, v_q.y) * mix(0.55, 1.0, n); ALPHA = 1.0;
}
