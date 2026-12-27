shader_type spatial;
render_mode shadows_disabled;
#define DUST // the same air as the land: worlds without info.dust get no haze on their water
#include "ow_common.gdshaderinc"
uniform sampler2D waves : filter_linear_mipmap, repeat_enable; uniform sampler2D water_map : hint_default_white, filter_linear, repeat_disable; // depth / 16 m
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable; uniform vec3 deep = vec3(0.03, 0.21, 0.32); uniform vec3 shallow = vec3(0.05, 0.45, 0.45); uniform float glint = 1.0; uniform float calm = 0.0; uniform float shade = 1.0; // calm: 1 = lake
varying vec3 v_w;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float dist = length(v_w - CAMERA_POSITION_WORLD); vec2 p = v_w.xz; float t = TIME;
	vec2 n1 = texture(waves, p * 0.021 + vec2(t * 0.012, t * 0.017)).xy * 2.0 - 1.0; vec2 n2 = texture(waves, p.yx * 0.0063 + vec2(-t * 0.0051, t * 0.0042)).xy * 2.0 - 1.0; vec2 n3 = texture(waves, p * 0.0011 + vec2(t * 0.0009, -t * 0.0007)).xy * 2.0 - 1.0;
	float f1 = 1.0 / (1.0 + dist * 0.004); vec2 n = n1 * 0.55 * f1 + n2.yx * 0.60 * mix(0.45, 1.0, f1) + n3 * 0.45; n *= mix(0.42, 0.16, smoothstep(300.0, 4000.0, dist)) * mix(1.0, 0.35, calm);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(n.x, 1.0, -n.y)), 0.0)).xyz);
	vec2 muv = (p + 1537.5) / 3072.0; vec2 e = step(abs(muv - 0.5), vec2(0.498)); float inside = e.x * e.y; float depth = mix(16.0, texture(water_map, muv).r * 16.0, inside); float sh = exp(-depth * 0.30);
	vec3 body = mix(deep, shallow, sh) * (0.85 + 0.3 * texture(noise_tex, p * 0.0014).r); vec4 fz = texture(noise_tex, p * 0.045 + n1 * 0.02 + vec2(t * 0.01, 0.0)); float band = sin(depth * 2.4 - t * 0.9 + fz.r * 5.0) * 0.5 + 0.5;
	float foam = smoothstep(1.9, 0.0, depth) * smoothstep(0.35, 0.75, fz.g * 0.7 + band * 0.45) + smoothstep(0.75, 0.15, depth) * 0.8; foam += smoothstep(4.0, 1.0, depth) * smoothstep(0.68, 0.85, fz.g) * 0.6;
	foam = clamp(foam * inside, 0.0, 1.0) * (1.0 - calm * 0.85); ALBEDO = mix(body, vec3(0.88, 0.91, 0.91), foam) * shade; ROUGHNESS = mix(mix(0.10, 0.24, smoothstep(100.0, 3000.0, dist)), 0.9, foam); SPECULAR = 0.85; METALLIC = 0.0; FOG = dust_fog(v_w);
}
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0); DIFFUSE_LIGHT += (nl * 0.6 + 0.2) * ATTENUATION * LIGHT_COLOR / PI; vec3 h = normalize(VIEW + LIGHT); float nh = clamp(dot(NORMAL, h), 0.0, 1.0); float a = ROUGHNESS * ROUGHNESS + 0.012; float a2 = a * a; float d = nh * nh * (a2 - 1.0) + 1.0;
	SPECULAR_LIGHT += min(a2 / (PI * d * d) * (0.02 + 0.98 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0)) * 2.4, 2.2) * glint * ATTENUATION * LIGHT_COLOR / PI;
}
