shader_type spatial;
render_mode cull_disabled, specular_disabled, shadows_disabled;
#include "common.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform sampler2D atlas_n : filter_linear_mipmap;
uniform vec4 size01 = vec4(9.6, 19.2, 12.0, 12.6);
uniform vec2 size2 = vec2(12.6, 9.6);
uniform float lod_near = 60.0;
varying float v_sun; varying float v_ao; varying float fade; varying vec3 v_r; varying vec3 v_d; varying vec3 tint; varying float v_y;
const float trans = 0.5;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 dir = cam_pos - o; float dist = length(dir); dir.y = 0.0; dir = normalize(dir);
	fade = INSTANCE_CUSTOM.b < lod_near + 2.0 ? /* b: distance to the road; farther trees have no mesh */ clamp((dist - lod_near) / 4.0 + 1.0, 0.0, 1.0) : 1.0;
	float sp = floor(INSTANCE_CUSTOM.r + 0.5);
	vec2 size = sp < 0.5 ? size01.xy : (sp < 1.5 ? size01.zw : size2);
	vec3 bx = MODEL_MATRIX[0].xyz; vec3 bz = MODEL_MATRIX[2].xyz; float s = length(bx);
	float az = atan(dot(dir, bx), dot(dir, bz));
	float k = mod(floor(az / (PI * 0.25) + 0.5), 8.0);
	vec3 right = cross(vec3(0.0, 1.0, 0.0), dir);
	vec2 q = VERTEX.xy; // -.5..5, 0..1
	vec3 w = o + (right * q.x * size.x + vec3(0.0, q.y * size.y - 0.2, 0.0)) * s;
	UV = vec2((k + 0.5 + q.x * 0.97) / 8.0, (sp + 1.0 - 0.012 - q.y * 0.976) / 4.0);
	v_r = (VIEW_MATRIX * vec4(right, 0.0)).xyz; v_d = (VIEW_MATRIX * vec4(dir, 0.0)).xyz; v_y = q.y;
	float r = hash12(o.xz);
	tint = mix(vec3(0.90, 0.94, 0.88), vec3(1.14, 1.08, 0.94), r);
	vec3 sh = textureLod(shadow_map, map_uv(o), 0.0).rgb;
	// same baked shade as the mesh, plus a share for the realtime shadow the mesh gets and this does not
	v_sun = sh.r * mix(1.0, sh.g, 0.35 * (1.0 - q.y) + (rt_shadow > 0.0 ? 0.3 : 0.0)); v_ao = 1.0;
	if (fade <= 0.0) w = o;
	VERTEX = w;
	NORMAL = dir;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() {
	vec4 t = texture(atlas, UV);
	vec3 n = texture(atlas_n, UV).xyz * 2.0 - 1.0; // read before any discard: mip level is undefined after it
	if (fade < 1.0 && fade < 1.0 - ign(FRAGCOORD.xy)) discard; // fills the gaps the mesh leaves
	if (t.a < 0.38) discard;
	NORMAL = normalize(v_r * n.x + (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * n.y + v_d * n.z);
	ALBEDO = t.rgb * tint * 1.12 * mix(0.62, 1.06, smoothstep(0.15, 0.9, v_y + n.y * 0.22));
	AO = mix(0.55, 1.0, v_y) * mix(0.7, 1.0, n.y * 0.5 + 0.5);
	ROUGHNESS = 1.0;
	FOG = air_fog((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD);
}
#include "foliage_light.gdshaderinc"
