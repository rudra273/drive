render_mode cull_disabled, specular_disabled;
// Trees and plants, near and mid mesh. UV2.x shade, |UV2.y| wind; UV2.y < 0 marks snow, bark and bare wood: no colour variation.
#include "res://worlds/kit_nature/shaders/nature.gdshaderinc"
uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform float wind = 1.0;
varying float v_sun; varying float v_leaf; varying float v_ao; varying vec3 v_t; varying vec3 v_n; varying flat float v_f; varying flat float v_card;
#ifdef DUST
varying vec4 v_fog;
#endif
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; float d = distance(o, cam_pos); v_f = lod_fade(d);
	float r = h12(o.xz); v_leaf = UV2.y < 0.0 ? 0.0 : 1.0;
	vec4 l = textureLod(light_map, map_uv(o), 0.0); v_sun = sun_of(l.rgb);
	v_t = COLOR.rgb * mix(vec3(1.0), mix(vec3(0.88, 0.93, 0.86), vec3(1.14, 1.07, 0.94), r), v_leaf) * pow(UV2.x, 0.6);
	v_ao = l.a * mix(0.62, 1.0, clamp(VERTEX.y / 12.0, 0.0, 1.0)) * clamp(UV2.x + 0.15, 0.4, 1.0);
	float t = TIME * 1.3 + r * 30.0; float w = abs(UV2.y) * wind;
	VERTEX.xz += (vec2(sin(t), cos(t * 0.8)) * 0.05 + vec2(sin(t * 3.1 + VERTEX.y), cos(t * 2.7 + VERTEX.x)) * 0.03) * w;
	VERTEX *= v_f == 0.0 ? 0.0 : lod_size(d);
	bool row2 = UV.y > 0.375 && UV.y < 0.625;   // free-standing leaf cards, by their place in the atlas
	v_card = (UV.y > 0.125 && UV.y < 0.375 && UV.x > 0.25) || (row2 && (UV.x < 0.25 || (UV.x > 0.5 && UV.x < 0.75))) ? 1.0 : 0.0;
	v_n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
#ifdef DUST
	v_fog = dust_fog((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
#endif
}
void fragment() {
	// everything that needs neighbouring pixels comes before the first discard; after it the derivatives are undefined
	vec4 t = texture(atlas, UV);
	float mip = max(log2(max(length(dFdx(UV)), length(dFdy(UV))) * 1024.0), 0.0);
	float edge = v_card > 0.5 ? abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), normalize(VERTEX))) : 1.0;
	if (lod_drop(v_f, FRAGCOORD.xy)) discard;
	if (edge < 0.16) discard;                          // seen edge-on a card is only a streak
	if (t.a * (1.0 + mip * 0.14) < 0.42) discard;      // thin leaves would vanish in the small mipmaps
	vec3 a = t.rgb * v_t * 1.12;
	if (v_leaf < 0.5 && !FRONT_FACING) a *= vec3(0.50, 0.56, 0.52);   // the underside of a snowy branch is in its own shade
	ALBEDO = a; NORMAL = normalize(v_n); AO = v_ao; ROUGHNESS = 1.0;
#ifdef DUST
	FOG = v_fog;
#endif
}
#include "res://worlds/kit_nature/shaders/leaf_light.gdshaderinc"
