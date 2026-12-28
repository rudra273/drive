render_mode cull_disabled, specular_disabled;
// Ground cover without instance data: a jittered block of clumps that asks the maps where it stands.
#include "ow_common.gdshaderinc"
uniform highp sampler2D height_tex : filter_nearest_mipmap, repeat_disable;
uniform sampler2D control_tex : filter_linear, repeat_disable; uniform sampler2D macro_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D albedo_tex : hint_default_white, filter_linear_mipmap;
uniform float range = 40.0; uniform float wind = 1.0; uniform vec3 tint = vec3(1.0); uniform vec2 size_ = vec2(0.6, 1.3); uniform float solid = 0.0; // 1: pebbles and other opaque meshes, coloured by the ground
uniform vec2 cells = vec2(0.0, 1.0); uniform float ucell = 0.25;
varying float v_sun; varying float v_ao; varying vec3 v_t;
uniform float h0 = 0.0;
float hgt1(vec2 p) { vec2 f = clamp((p + 1536.0) / 3.0, vec2(0.0), vec2(1022.99)); ivec2 i = ivec2(f); vec2 u = f - vec2(i); float b = texelFetch(height_tex, i + ivec2(1, 0), 0).r; float c = texelFetch(height_tex, i + ivec2(0, 1), 0).r;
	if (u.x + u.y < 1.0) { float a = texelFetch(height_tex, i, 0).r; return a + (b - a) * u.x + (c - a) * u.y; } float d = texelFetch(height_tex, i + ivec2(1, 1), 0).r; return d + (c - d) * (1.0 - u.x) + (b - d) * (1.0 - u.y); }
#ifdef DUST
varying vec4 v_fog;
#endif
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; float r = hash12(o.xz * 1.37); float r2 = hash12(o.zx * 2.11 + 5.0); vec2 muv = map_uv(o); vec4 ctl = textureLod(control_tex, muv, 0.0); float d = distance(o.xz, cam_pos.xz);
	float k = step(r2, ctl.a * 1.05 - 0.05) * (1.0 - smoothstep(range * (0.5 + 0.35 * r), range * (0.68 + 0.32 * r), d)) * mix(size_.x, size_.y, r * r);
	UV.x = fract(UV.x / ucell) * ucell + (cells.x + floor(r2 * 97.0 - floor(r2 * 97.0 / cells.y) * cells.y)) * ucell;
	float a = r2 * 40.0; mat2 m = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))); VERTEX.xz = m * VERTEX.xz; NORMAL.xz = m * NORMAL.xz;
	vec4 l = textureLod(light_map, muv, 0.0); v_sun = sun_at(l.rgb, o); vec3 g = textureLod(macro_tex, muv, 1.0).rgb; float gl = dot(g, vec3(0.3, 0.6, 0.1));
	v_t = tint * mix(0.85, 1.12, r) * mix(mix(vec3(1.0), g / max(gl, 0.05), 0.5) * pow(max(UV2.x, 0.01), 0.6), g * mix(0.75, 1.15, r2), solid); v_ao = l.a * clamp(UV2.x, 0.3, 1.0);
	float t = TIME * 2.2 + dot(o.xz, vec2(0.35, 0.21)); VERTEX.xz += vec2(sin(t) + 0.5 * sin(t * 2.7), cos(t * 0.9)) * 0.16 * UV2.y * wind; VERTEX *= k; VERTEX.y += (k > 0.0 ? h0 + 655.35 * hgt1(o.xz) : -500.0) - o.y; if (solid < 0.5) NORMAL = vec3(0.0, 1.0, 0.0);
#ifdef DUST
	v_fog = dust_fog(o);
#endif
}
void fragment() { vec4 t = texture(albedo_tex, UV); if (solid < 0.5) { if (t.a < 0.4) discard; ALBEDO = t.rgb * v_t; } else ALBEDO = v_t; if (!FRONT_FACING) NORMAL = -NORMAL; AO = v_ao; ROUGHNESS = 1.0;
#ifdef DUST
	FOG = v_fog;
#endif
}
#include "leaf_light.gdshaderinc"
