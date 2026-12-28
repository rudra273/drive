shader_type spatial;
render_mode cull_disabled, specular_disabled, shadows_disabled;
// impostor.gdshader for worlds with info.dust: the low mist lies over it.
// Distant trees: 8 views x rows atlas (world/build/veg.py layout), upright quads.
#define DUST
#include "ow_common.gdshaderinc"
#include "lod.gdshaderinc"
uniform sampler2D albedo_tex : filter_linear_mipmap; uniform sampler2D normal_tex : filter_linear_mipmap;
uniform vec2 imp_size = vec2(9.6, 19.2); uniform float imp_row = 0.0; uniform float imp_rows = 4.0; uniform vec3 tint = vec3(1.0); uniform float sat = 1.0;
varying float v_sun; varying vec3 v_t; varying vec3 v_r; varying vec3 v_d; varying float v_y; varying flat float v_cut; varying flat vec2 v_view; varying vec4 v_fog;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; vec3 dir = cam_pos - o; dir.y = 0.0; dir = normalize(dir); vec3 bx = MODEL_MATRIX[0].xyz; vec2 ls = lod_dissolve(o, cam_pos); v_cut = ls.y; float s = length(bx) * ls.x;
	float va = atan(dot(dir, bx), dot(dir, MODEL_MATRIX[2].xyz)) / (PI * 0.25) + 8.0; float k = 0.0;
	if (lod_fade > 0.0) v_view = vec2(mod(floor(va), 8.0), smoothstep(0.40, 0.60, fract(va))); else { k = mod(floor(va + 0.5), 8.0); v_view = vec2(0.0); } vec3 right = cross(vec3(0.0, 1.0, 0.0), dir); vec2 q = VERTEX.xy;
	vec3 w = o + (right * q.x * imp_size.x + vec3(0.0, q.y * imp_size.y - 0.2, 0.0)) * s; UV = vec2((k + 0.5 + q.x * 0.97) / 8.0, (imp_row + 0.988 - q.y * 0.976) / imp_rows);
	v_r = (VIEW_MATRIX * vec4(right, 0.0)).xyz; v_d = (VIEW_MATRIX * vec4(dir, 0.0)).xyz; v_y = q.y; v_t = tint * mix(vec3(0.90, 0.94, 0.88), vec3(1.14, 1.08, 0.94), hash12(o.xz)); v_sun = sun_of(textureLod(light_map, map_uv(o), 0.0).rgb);
	v_fog = dust_fog(w);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0); VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() {
	vec2 uv = UV; vec2 gx = dFdx(UV); vec2 gy = dFdy(UV); float ns = lod_noise(FRAGCOORD.xy);
	if (v_cut != 0.0 && lod_out(v_cut, ns)) discard;
	if (lod_fade > 0.0) uv.x += mod(v_view.x + (lod_noise(FRAGCOORD.yx + 17.0) < v_view.y ? 1.0 : 0.0), 8.0) / 8.0; // the next of the 8 pictures dissolves in instead of jumping
	vec4 t = textureGrad(albedo_tex, uv, gx, gy); if (t.a < 0.38) discard; vec3 n = textureGrad(normal_tex, uv, gx, gy).xyz * 2.0 - 1.0; NORMAL = normalize(v_r * n.x + (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * n.y + v_d * n.z);
	ALBEDO = mix(vec3(dot(t.rgb, vec3(0.3, 0.6, 0.1))), t.rgb, sat) * v_t * 1.12 * mix(0.62, 1.06, smoothstep(0.15, 0.9, v_y + n.y * 0.22)); AO = mix(0.55, 1.0, v_y) * mix(0.7, 1.0, n.y * 0.5 + 0.5); ROUGHNESS = 1.0; FOG = v_fog;
}
#include "leaf_light.gdshaderinc"
