render_mode cull_disabled, specular_disabled, shadows_disabled;
// Far trees, all kinds in one atlas and one material. Four drawn views, the other four are their mirror images.
// Mesh data: VERTEX.xy = corner (-0.5..0.5, 0..1), UV2 = width, height, CUSTOM0 = atlas rectangle of the first view, CUSTOM1 = centre x, z, foot y, 1 = snow.
#include "res://worlds/kit_nature/shaders/nature.gdshaderinc"
uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform sampler2D atlas_n : filter_linear_mipmap, repeat_disable;   // rg: normal seen from the camera, b: ambient light
varying float v_sun; varying float v_leaf; varying vec3 v_t; varying vec3 v_r; varying vec3 v_d; varying vec3 v_u; varying flat float v_f; varying flat float v_m; varying float v_amb;
#ifdef DUST
varying vec4 v_fog;
#endif
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; float d = distance(o, cam_pos); v_f = lod_fade(d);
	vec3 bx = MODEL_MATRIX[0].xyz, by = MODEL_MATRIX[1].xyz, bz = MODEL_MATRIX[2].xyz; float s = length(bx);
	vec3 c = o + bx * CUSTOM1.x + bz * CUSTOM1.y;
	vec3 dir = cam_pos - c; dir.y = 0.0; dir = normalize(dir + vec3(0.0, 0.0, 1e-4));
	float k = mod(floor(atan(dot(dir, bx), dot(dir, bz)) / (PI * 0.25) + 0.5), 8.0);
	v_m = k > 3.5 ? -1.0 : 1.0; k = mod(k, 4.0);
	vec3 right = cross(vec3(0.0, 1.0, 0.0), dir); vec2 q = VERTEX.xy;
	vec3 w = o + ((c - o) + right * q.x * UV2.x * s + by * (CUSTOM1.z + q.y * UV2.y)) * (v_f == 0.0 ? 0.0 : lod_size(d));
	UV = CUSTOM0.xy + vec2((k + 0.5 + q.x * v_m) * CUSTOM0.z, (1.0 - q.y) * CUSTOM0.w);
	v_r = (VIEW_MATRIX * vec4(right, 0.0)).xyz; v_d = (VIEW_MATRIX * vec4(dir, 0.0)).xyz; v_u = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	v_leaf = 1.0 - CUSTOM1.w; vec4 l = textureLod(light_map, map_uv(o), 0.0); v_sun = sun_of(l.rgb); v_amb = l.a;
	v_t = COLOR.rgb * mix(vec3(1.0), mix(vec3(0.88, 0.93, 0.86), vec3(1.14, 1.07, 0.94), h12(o.xz)), v_leaf);
#ifdef DUST
	v_fog = dust_fog(w);
#endif
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}
void fragment() {
	vec4 t = texture(atlas, UV); vec3 n = texture(atlas_n, UV).xyz;   // before any discard, or the mipmap level is undefined
	if (lod_drop(v_f, FRAGCOORD.xy)) discard;
	if (t.a < 0.40) discard;
	vec2 e = (n.xy * 2.0 - 1.0) * vec2(v_m, 1.0);
	NORMAL = normalize(v_r * e.x + v_u * e.y + v_d * sqrt(max(1.0 - dot(e, e), 0.04)));
	ALBEDO = t.rgb * v_t * 1.12; AO = n.z * v_amb; ROUGHNESS = 1.0;
#ifdef DUST
	FOG = v_fog;
#endif
}
#include "res://worlds/kit_nature/shaders/leaf_light.gdshaderinc"
