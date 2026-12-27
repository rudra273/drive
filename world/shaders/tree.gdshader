shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "common.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform float lod_near = 0.0; // hidden below
uniform float lod_far = 60.0; // hidden above
uniform float wind = 1.0;
varying float v_sun; varying float v_ao; varying float fade; varying float v_in; varying vec3 v_n; varying vec3 tint;
const float trans = 0.55;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float d = distance(o, cam_pos);
	fade = clamp((lod_far - d) / 4.0, 0.0, 1.0);
	float fi = lod_near > 0.0 && INSTANCE_CUSTOM.b < lod_near + 2.0 ? clamp((d - lod_near) / 4.0 + 1.0, 0.0, 1.0) : 1.0;
	v_in = fi < 1.0 ? 1.0 : 0.0; // fading in: takes exactly the pixels the version fading out drops
	fade = min(fade, fi);
	float r = hash12(o.xz);
	tint = mix(vec3(0.90, 0.94, 0.88), vec3(1.14, 1.08, 0.94), r) * pow(UV2.x, 0.6);
	vec3 sh = textureLod(shadow_map, map_uv(o), 0.0).rgb;
	float up = clamp(VERTEX.y / 12.0, 0.0, 1.0);
	v_sun = sh.r * mix(1.0, sh.g, 0.35 * (1.0 - up)); v_ao = mix(0.62, 1.0, up) * clamp(UV2.x + 0.15, 0.4, 1.0);
	float t = TIME * 1.3 + r * 30.0;
	VERTEX.xz += (vec2(sin(t), cos(t * 0.8)) * 0.05 + vec2(sin(t * 3.1 + VERTEX.y), cos(t * 2.7 + VERTEX.x)) * 0.03) * UV2.y * wind;
	if (fade <= 0.0) VERTEX = vec3(0.0);
	v_n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec4 t = texture(atlas, UV);
	if (fade < 1.0) { float g = ign(FRAGCOORD.xy); if (fade < (v_in > 0.5 ? 1.0 - g : g)) discard; }
	if (t.a < 0.42) discard;
	ALBEDO = t.rgb * tint * 1.12;
	NORMAL = normalize(v_n);
	AO = v_ao;
	ROUGHNESS = 1.0;
	FOG = air_fog((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD);
}
#include "foliage_light.gdshaderinc"
