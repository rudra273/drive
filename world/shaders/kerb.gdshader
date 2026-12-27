shader_type spatial;
#include "common.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 v_w; varying float v_sun;
float stripe_(float d, float f) { return clamp((0.02 - abs(d)) / f + 0.5, 0.0, 1.0) * min(1.0, 0.04 / f); }
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 sh = texture(shadow_map, map_uv(v_w)).rgb;
	v_sun = baked_sun(sh, length(v_w - cam_pos));
	vec4 n = texture(noise_tex, UV * vec2(0.4, 0.13));
	float f = fwidth(UV.y) + 0.01; float p = abs(mod(UV.y, 3.0) - 1.5) - 0.75;
	vec3 c = mix(vec3(0.78, 0.775, 0.75), vec3(0.66, 0.12, 0.10), mix(clamp(p / f + 0.5, 0.0, 1.0), 0.5, smoothstep(1.0, 3.0, f)));
	c *= 0.80 + 0.26 * n.r; c = mix(c, vec3(0.30), smoothstep(0.52, 0.85, n.g) * 0.55);
	float jt = stripe_(fract(UV.y / 1.5) * 1.5 - 0.02, f); c *= 1.0 - 0.25 * jt;
	ALBEDO = c; ROUGHNESS = 0.7; SPECULAR = 0.35; FOG = air_fog(v_w, CAMERA_POSITION_WORLD); AO = sqrt(sh.b);
}
void light() { DIFFUSE_LIGHT += lam(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * v_sun * LIGHT_COLOR / PI; }
