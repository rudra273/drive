shader_type spatial;
// Street furniture. UV2.x: 0 plain, 1 2 3 traffic light red amber green, 4 lamp head, 5 lit panel, 6 neon tube sign, 7 car glass, 8 car paint (both mirror the sky).
#include "kit.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform float signal_time = -1.0;   // seconds; below 0 uses TIME
varying flat float v_k;
varying vec3 v_w;
varying float v_g;
void vertex() {
	v_k = floor(UV2.x + 0.5); v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; v_g = 1.0;
	if (v_k > 0.5 && v_k < 3.5) {      // 24 s cycle, crossing directions half a cycle apart
		vec3 n = abs(mat3(MODEL_MATRIX) * NORMAL);
		float t = fract((signal_time < 0.0 ? TIME : signal_time) / 24.0 + (n.x > n.z ? 0.5 : 0.0));
		float s = t < 0.40 ? 3.0 : (t < 0.48 ? 2.0 : 1.0);
		v_g = s == v_k ? 1.0 : 0.0;
	}
	if (v_k > 5.5 && v_k < 6.5) { float s = h12(MODEL_MATRIX[3].xz); v_g = s > 0.8 ? 0.75 + 0.25 * step(0.12, fract(sin(floor(TIME * 9.0) + s) * 437.5)) : 1.0; }
}
void fragment() {
	vec3 t = texture(atlas, UV).rgb;
	vec3 e = vec3(0.0), a = t * COLOR.rgb;
	if (v_k > 6.5) {
		vec3 vd = normalize(v_w - CAMERA_POSITION_WORLD), n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), r = reflect(vd, n);
		float f = pow(1.0 - clamp(-dot(vd, n), 0.0, 1.0), 4.0) * (v_k > 7.5 ? 0.30 : 0.55) + (v_k > 7.5 ? 0.035 : 0.16);
		e = mix(vec3(dot(sky_hor, vec3(0.12))), mix(sky_hor * 0.55, sky_top, smoothstep(0.15, 0.75, r.y)), smoothstep(-0.12, 0.10, r.y)) * f;
		e += lamps * lamp_col * f * 0.9 * smoothstep(0.02, 0.22, r.y) * (1.0 - smoothstep(0.30, 0.70, r.y));   // lit shops and lamps across the street
	}
	else if (v_k > 5.5) e = t * v_g * (0.22 + 1.35 * lamps);
	else if (v_k > 4.5) e = a * (0.06 + 0.95 * lamps);
	else if (v_k > 3.5) e = a * 2.6 * lamps;
	else if (v_k > 0.5) { e = a * v_g * 1.7; a *= 0.30; }
	e += a * lamps * (night_amb * 3.0 + lamp_col * lamp_wall(v_w.y - NODE_POSITION_WORLD.y, v_w) * 0.55);
	ALBEDO = a; EMISSION = e; ROUGHNESS = 0.6; SPECULAR = 0.3; FOG = kit_fog(v_w, CAMERA_POSITION_WORLD);
}
void light() {
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0), 40.0) * 0.25 * ATTENUATION * LIGHT_COLOR / PI;
}
