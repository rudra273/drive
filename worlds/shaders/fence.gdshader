shader_type spatial;
// Wire fence beside a race track: UV in metres. Close up single wires, farther away an even veil, so it never flickers.
render_mode cull_disabled, depth_draw_never;
#define DUST
#include "ow_common.gdshaderinc"
varying vec3 v_w; varying float v_sun;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	v_sun = sun_at(texture(light_map, map_uv(v_w)).rgb, v_w);
	const float P = 0.16; const float W = 0.012; vec2 g = UV / P; vec2 fw = fwidth(g) + 1e-4; vec2 d = min(fract(g), 1.0 - fract(g));
	vec2 l = clamp((vec2(W * 0.5 / P) - d) / fw + 0.5, 0.0, 1.0) * min(vec2(1.0), vec2(W / P) / fw); float wire = max(l.x, l.y);
	ALPHA = clamp(mix(wire, W / P * 1.8, smoothstep(0.25, 0.7, max(fw.x, fw.y))), 0.0, 1.0) * 0.9;
	ALBEDO = COLOR.rgb; ROUGHNESS = 0.6; SPECULAR = 0.3; EMISSION = COLOR.rgb * texture(pool_map, map_uv(v_w)).rgb * lamps; FOG = dust_fog(v_w);
}
void light() { DIFFUSE_LIGHT += 0.7 * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0) * LIGHT_COLOR / PI; }
