render_mode cull_disabled, specular_disabled;
// Trees and shrubs. UV2.x shade, UV2.y wind.
#include "ow_common.gdshaderinc"
#include "lod.gdshaderinc"
uniform sampler2D albedo_tex : filter_linear_mipmap; uniform float wind = 1.0; uniform vec3 tint = vec3(1.0); uniform float sat = 1.0; uniform float cut = 0.42; uniform float ucell = 0.0; uniform vec4 cols = vec4(0.0, 1.0, 2.0, 3.0); // > 0: atlas columns picked per instance
varying float v_sun; varying float v_ao; varying vec3 v_t; varying vec3 v_n;
#ifdef DUST
varying vec4 v_fog;
#endif
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; float r = hash12(o.xz); if (ucell > 0.0) UV.x = fract(UV.x / ucell) * ucell + cols[int(INSTANCE_CUSTOM.x * 3.999)] * ucell;
	vec4 l = textureLod(light_map, map_uv(o), 0.0); v_sun = sun_at(l.rgb, o); v_ao = l.a * clamp(UV2.x + 0.15, 0.4, 1.0); v_t = tint * mix(vec3(0.90, 0.92, 0.90), vec3(1.12, 1.08, 1.0), r) * pow(UV2.x, 0.6);
	float t = TIME * 1.3 + r * 30.0; VERTEX.xz += (vec2(sin(t), cos(t * 0.8)) * 0.05 + vec2(sin(t * 3.1 + VERTEX.y), cos(t * 2.7 + VERTEX.x)) * 0.03) * UV2.y * wind;
	VERTEX *= lod_scale(o, cam_pos); v_n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
#ifdef DUST
	v_fog = dust_fog(o);
#endif
}
void fragment() { vec4 t = texture(albedo_tex, UV); if (t.a < cut) discard; ALBEDO = mix(vec3(dot(t.rgb, vec3(0.3, 0.6, 0.1))), t.rgb, sat) * v_t * 1.12; NORMAL = normalize(v_n); AO = v_ao; ROUGHNESS = 1.0;
#ifdef DUST
	FOG = v_fog;
#endif
}
#include "leaf_light.gdshaderinc"
