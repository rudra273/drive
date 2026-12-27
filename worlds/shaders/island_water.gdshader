shader_type spatial;
render_mode shadows_disabled;
// Lagoon and open sea. Opaque: the sand bed is looked up in the ground colour map and dimmed by the water above it, so there is no blending cost.
#define DUST
#include "ow_common.gdshaderinc"
uniform sampler2D waves : filter_linear_mipmap, repeat_enable; uniform sampler2D water_map : hint_default_white, filter_linear, repeat_disable; // depth / 16 m
uniform sampler2D macro_tex : hint_default_white, filter_linear_mipmap, repeat_disable; // colour of the bed
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable; uniform vec3 deep = vec3(0.012, 0.165, 0.30); uniform vec3 shallow = vec3(0.055, 0.60, 0.62); uniform float glint = 1.0; uniform float calm = 0.0; uniform float shade = 1.0;
varying vec3 v_w; varying float v_sun;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 cv = CAMERA_POSITION_WORLD - v_w; float dist = length(cv); vec2 p = v_w.xz; float t = TIME;
	vec2 muv = (p + 1537.5) / 3072.0; vec2 e = step(abs(muv - 0.5), vec2(0.498)); float inside = e.x * e.y; float depth = mix(16.0, texture(water_map, muv).r * 16.0, inside);
	float sheltered = smoothstep(5.0, 1.0, depth);
	vec2 n0 = texture(waves, p * 0.083 + vec2(-t * 0.021, t * 0.026)).xy * 2.0 - 1.0; vec2 n1 = texture(waves, p * 0.021 + vec2(t * 0.012, t * 0.017)).xy * 2.0 - 1.0; vec2 n2 = texture(waves, p.yx * 0.0063 + vec2(-t * 0.0051, t * 0.0042)).xy * 2.0 - 1.0; vec2 n3 = texture(waves, p * 0.0011 + vec2(t * 0.0009, -t * 0.0007)).xy * 2.0 - 1.0;
	float f1 = 1.0 / (1.0 + dist * 0.004); float f0 = 1.0 / (1.0 + dist * 0.03);
	vec2 n = n0 * 0.45 * f0 + n1 * 0.50 * f1 + n2.yx * 0.55 * mix(0.45, 1.0, f1) + n3 * 0.45; n *= mix(0.36, 0.15, smoothstep(300.0, 4000.0, dist)) * mix(1.0, 0.55, max(sheltered, calm));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(n.x, 1.0, -n.y)), 0.0)).xyz);
	// light path: down and back up to the eye, longer at a flat angle
	float path = depth * (1.0 + 0.55 / max(cv.y / dist + 0.25, 0.25)); vec4 lm = texture(light_map, muv); v_sun = mix(1.0, dot(lm.rgb, sun_sel.xyz) + sun_sel.w, inside);
	vec2 ref = (n0 * 0.5 + n1) * min(depth, 2.0) * 0.00035; vec3 bed = texture(macro_tex, muv + ref).rgb;
	// caustics: two drifting ridge patterns, only near and in clear shallow water
	float c1 = texture(noise_tex, p * 0.11 + n1 * 0.05 + vec2(t * 0.013, t * 0.008)).g; float c2 = texture(noise_tex, p.yx * 0.093 - n1 * 0.05 - vec2(t * 0.010, t * 0.012)).g; float ca = pow(1.0 - clamp(abs(c1 - c2) * 5.0, 0.0, 1.0), 3.0);
	bed *= 0.94 + ca * 0.55 * smoothstep(0.1, 0.7, depth) * smoothstep(5.0, 1.5, depth) * smoothstep(120.0, 20.0, dist);
	vec3 through = exp(-path * vec3(0.62, 0.20, 0.165)); vec3 body = mix(deep, shallow, exp(-depth * 0.17)) * mix(0.90, 1.10, texture(noise_tex, p * 0.0014).r);
	vec3 col = bed * through + body * (1.0 - exp(-path * vec3(0.55, 0.26, 0.24)));
	col *= 1.0 + 0.34 * smoothstep(1.8, 0.1, depth) * inside * (1.0 - calm); // the thin water over the sand is the brightest strip of the beach
	// foam: a thin wash line, two or three waves rolling in, and white water where the reef breaks the swell
	vec4 fz = texture(noise_tex, p * 0.052 + n1 * 0.03 + vec2(t * 0.008, 0.0)); vec4 fy = texture(noise_tex, p * 0.21 + n1 * 0.05); float lace = fz.g * 0.6 + fy.g * 0.4; float swash = 0.16 + 0.11 * sin(t * 0.55 + texture(noise_tex, p * 0.004).r * 14.0);
	float wash = smoothstep(swash + 0.14, swash, depth) * smoothstep(0.30, 0.58, lace + 0.30 * smoothstep(0.05, swash, depth));
	float ph = fract(depth * 0.85 + t * 0.075 + fz.r * 0.35 + texture(noise_tex, p * 0.006).r * 1.5); float roll = smoothstep(0.72, 0.97, ph) * smoothstep(1.0, 0.985, ph) * smoothstep(1.05, 0.40, depth) * smoothstep(0.36, 0.60, lace) * (1.0 - calm);
	float surf = smoothstep(0.95, 0.5, depth) * smoothstep(0.52, 0.72, lace) * 0.10;
	float foam = clamp((wash * 1.05 + roll * 0.85 + surf) * inside, 0.0, 1.0) * mix(1.0, 0.55, smoothstep(300.0, 1500.0, dist)) * (1.0 - calm * 0.8);
	ALBEDO = mix(col, vec3(0.90, 0.93, 0.93), foam) * shade; ROUGHNESS = mix(mix(0.09, 0.24, smoothstep(100.0, 3000.0, dist)), 0.9, foam); SPECULAR = mix(0.50, 0.2, smoothstep(0.35, 0.0, depth)); METALLIC = 0.0; FOG = dust_fog(v_w);
}
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0); DIFFUSE_LIGHT += (nl * 0.62 + 0.22) * ATTENUATION * mix(0.6, 1.0, v_sun) * LIGHT_COLOR / PI; vec3 h = normalize(VIEW + LIGHT); float nh = clamp(dot(NORMAL, h), 0.0, 1.0); float a = ROUGHNESS * ROUGHNESS + 0.012; float a2 = a * a; float d = nh * nh * (a2 - 1.0) + 1.0;
	SPECULAR_LIGHT += min(a2 / (PI * d * d) * (0.02 + 0.98 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0)) * 2.4, 2.2) * glint * v_sun * ATTENUATION * LIGHT_COLOR / PI;
}
