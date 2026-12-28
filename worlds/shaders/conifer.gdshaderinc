render_mode cull_disabled, specular_disabled, alpha_to_coverage;
// Forest conifers (kit_trees): photographed branch cards. UV2.x crown shade, UV2.y wind. Bark lies at UV.x and UV.y > 0.5.
#include "ow_common.gdshaderinc"
#include "lod.gdshaderinc"
uniform sampler2D albedo_tex : filter_linear_mipmap; uniform float wind = 1.0; uniform vec3 tint = vec3(1.0); uniform vec3 bark = vec3(1.0);
uniform float shadow_cut = 0.66; // light falls through between the needles
varying float v_sun; varying float v_ao; varying vec3 v_t; varying vec3 v_n; varying float v_leaf; varying flat float v_cut;
#ifdef DUST
varying vec4 v_fog;
#endif
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; float r = hash12(o.xz); v_leaf = UV.x > 0.505 && UV.y > 0.505 ? 0.0 : 1.0;
	vec4 l = textureLod(light_map, map_uv(o), 0.0); v_sun = sun_at(l.rgb, o); v_ao = l.a * clamp(UV2.x + 0.15, 0.4, 1.0);
	v_t = mix(bark, tint * mix(vec3(0.86, 0.93, 0.92), vec3(1.16, 1.07, 0.92), r), v_leaf) * UV2.x * 1.22;
	float t = TIME * 1.3 + r * 30.0; VERTEX.xz += (vec2(sin(t), cos(t * 0.8)) * 0.05 + vec2(sin(t * 3.1 + VERTEX.y), cos(t * 2.7 + VERTEX.x)) * 0.03) * UV2.y * wind;
	vec2 ls = lod_dissolve(o, cam_pos); v_cut = ls.y; VERTEX *= ls.x; v_n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
#ifdef DUST
	v_fog = dust_fog(o);
#endif
}
void fragment() {
	// Soft edges through the multisampling (alpha to coverage): hard cut needles flicker while driving. A sharper mipmap (negative bias) flickers too and is slow on phones
	vec4 t = texture(albedo_tex, UV); float mip = max(log2(max(min(length(dFdx(UV)), length(dFdy(UV))), 1e-6) * 2048.0), 0.0);
	float al = t.a * (1.0 + mip * 0.10); float fw = fwidth(al);
	if (v_cut != 0.0 && lod_out(v_cut, lod_noise(FRAGCOORD.xy))) discard; // after everything that needs the neighbour pixels
	ALPHA = IN_SHADOW_PASS ? step(shadow_cut, t.a) : clamp((al - 0.40) / max(fw, 0.02) + 0.5, 0.0, 1.0); ALPHA_SCISSOR_THRESHOLD = 0.06; // needles would vanish in the small mipmaps
	ALBEDO = t.rgb * v_t; NORMAL = normalize(v_n); AO = v_ao; ROUGHNESS = 1.0;
#ifdef DUST
	FOG = v_fog;
#endif
}
#include "leaf_light.gdshaderinc"
