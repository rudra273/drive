shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "common.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform sampler2D macro_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float range = 45.0;
uniform float wind = 1.0;
uniform float grass = 1.0; // 1 grass clumps, 0 shrubs
varying float v_sun; varying vec3 tint; varying float v_ao;
const float trans = 0.5;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float d = distance(o, cam_pos); float r = INSTANCE_CUSTOM.g;
	float k = 1.0 - smoothstep(range * (0.45 + 0.3 * r), range * (0.65 + 0.35 * r), d);
	if (grass > 0.5) { UV.x += 0.5 * INSTANCE_CUSTOM.r; VERTEX.y *= 1.0 + 0.35 * INSTANCE_CUSTOM.r; } else { UV.x += INSTANCE_CUSTOM.r; }
	vec3 muv = vec3(map_uv(o), 0.0);
	vec3 sh = textureLod(shadow_map, muv.xy, 0.0).rgb;
	vec3 g = textureLod(macro_tex, muv.xy, 2.0).rgb; float gl = dot(g, vec3(0.3, 0.6, 0.1));
	tint = mix(vec3(1.0), g / max(gl, 0.05), 0.6) * pow(UV2.x, 0.6) * mix(0.88, 1.12, r) * (grass > 0.5 ? 1.12 : 1.10);
	v_sun = baked_sun(sh, d); v_ao = sqrt(sh.b) * clamp(UV2.x, 0.0, 1.0);
	float t = TIME * 2.2 + dot(o.xz, vec2(0.35, 0.21));
	VERTEX.xz += vec2(sin(t) + 0.5 * sin(t * 2.7), cos(t * 0.9)) * 0.22 * UV2.y * wind;
	VERTEX *= k;
	NORMAL = grass > 0.5 ? vec3(0.0, 1.0, 0.0) : NORMAL;
}
void fragment() {
	vec4 t = texture(atlas, UV);
	if (t.a < 0.4) discard;
	ALBEDO = t.rgb * tint;
	if (!FRONT_FACING) NORMAL = -NORMAL;
	AO = v_ao; ROUGHNESS = 1.0; FOG = air_fog((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD);
}
#include "foliage_light.gdshaderinc"
