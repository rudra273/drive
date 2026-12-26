// Buildings and props. UV: metres / tile, UV2.x: layer of the texture array, COLOR: tint and baked shade / 1.7.
// UV2.y: 0 plain, 1 painted (colour from the seed), 2 lamp, 3 always lit on its own at night (lighthouse), 4 + n window number n (the lit picture is the next layer).
// Seed: INSTANCE_CUSTOM.x 0..1, or the position when it is 0.
#include "res://worlds/kit_nature/shaders/nature.gdshaderinc"
uniform sampler2DArray atlas : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D pool_map : hint_default_black, filter_linear, repeat_disable;   // baked street-lamp light on the ground
varying vec3 v_t; varying flat float v_l; varying flat float v_k; varying vec4 v_s; varying vec3 v_e;
#ifdef DUST
varying vec4 v_fog;
#endif
const vec3 PAINT[8] = { vec3(0.86, 0.84, 0.78), vec3(0.30, 0.52, 0.56), vec3(0.90, 0.72, 0.34), vec3(0.76, 0.40, 0.32), vec3(0.36, 0.50, 0.36), vec3(0.66, 0.80, 0.82), vec3(0.24, 0.34, 0.50), vec3(0.94, 0.80, 0.68) };
#ifdef HILLS
const vec3 WALLS[8] = { vec3(0.94, 0.90, 0.78), vec3(0.55, 0.78, 0.86), vec3(0.95, 0.76, 0.36), vec3(0.92, 0.60, 0.56), vec3(0.62, 0.80, 0.60), vec3(0.96, 0.95, 0.92), vec3(0.72, 0.64, 0.82), vec3(0.95, 0.66, 0.42) };
const vec3 ROOFS[8] = { vec3(0.66, 0.26, 0.20), vec3(0.74, 0.76, 0.78), vec3(0.24, 0.46, 0.38), vec3(0.58, 0.30, 0.22), vec3(0.32, 0.46, 0.62), vec3(0.62, 0.62, 0.60), vec3(0.70, 0.32, 0.22), vec3(0.42, 0.54, 0.44) };
#endif
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz; vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; float d = distance(o, cam_pos);
	float s = floor((INSTANCE_CUSTOM.x > 0.001 ? INSTANCE_CUSTOM.x : h12(floor(o.xz * 0.5 + 0.5))) * 255.0 + 0.5);
	float k = floor(UV2.y + 0.5); v_l = floor(UV2.x + 0.5); v_t = COLOR.rgb * 1.7; v_k = k;
#ifdef HILLS
	if (k == 1.0) v_t *= WALLS[int(h12(vec2(s, 3.7)) * 7.99)];
	else if (k == -1.0) v_t *= ROOFS[int(h12(vec2(s, 9.1)) * 7.99)];
#else
	if (k == 1.0) v_t *= PAINT[int(h12(vec2(s, 3.7)) * 7.99)];
#endif
	if (k > 3.5) { v_k = lamps > 0.05 && h12(vec2(s * 0.37, k * 1.7)) < 0.68 ? 4.0 : 0.0; if (v_k > 0.5) v_l += 1.0; }
	v_s = textureLod(light_map, map_uv(w), 0.0); v_s.x = mix(sun_of(v_s.rgb), 1.0, smoothstep(6.0, 22.0, w.y - o.y));
	v_e = lamps > 0.0 ? textureLod(pool_map, map_uv(w), 0.0).rgb * lamps * exp(-max(w.y - o.y, 0.0) * 0.16) : vec3(0.0);
	if ((lod_hi > 0.0 && d >= lod_hi) || d < lod_lo) VERTEX = vec3(0.0);
	VERTEX *= lod_size(d);
#ifdef DUST
	v_fog = dust_fog(w);
#endif
}
void fragment() {
	vec3 t = texture(atlas, vec3(UV, v_l)).rgb; vec3 a = t * v_t, e = a * v_e;
	if (v_k > 3.5) { float g = smoothstep(0.16, 0.30, t.r - t.b); a = t * v_t * mix(1.8, 0.35, g); e = a * v_e + t * g * min(lamps, 1.0) * 1.05; }
	else if (v_k > 1.5 && v_k < 3.5) e = a * min(lamps, 1.0) * vec3(1.15, 1.02, 0.80);
	ALBEDO = a; EMISSION = e; ROUGHNESS = 0.9; SPECULAR = 0.2; AO = mix(v_s.a, 1.0, 0.3);
#ifdef DUST
	FOG = v_fog;
#endif
}
void light() { DIFFUSE_LIGHT += LAM(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_s.x : 1.0) * LIGHT_COLOR / PI; }
