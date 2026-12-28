shader_type spatial;
render_mode shadows_disabled;
// River, brook and lake of Forest Trails: hills_water.gdshader for shallow water. water.png holds metres / 4, so the 20 cm of a ford can be told from the river. Opaque.
#define DUST
#include "ow_common.gdshaderinc"
uniform sampler2D waves : filter_linear_mipmap, repeat_enable; uniform sampler2D water_map : hint_default_white, filter_linear, repeat_disable; // depth / 4 m
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable; uniform vec3 deep = vec3(0.06, 0.13, 0.11); uniform vec3 shallow = vec3(0.20, 0.27, 0.20); uniform float glint = 1.0; uniform float calm = 1.0; uniform float shade = 1.0;
varying vec3 v_w; varying float v_sun;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 fn = normalize(cross(dFdy(v_w), dFdx(v_w))); fn *= sign(fn.y + 1e-4); float dist = length(v_w - cam_pos); float t = TIME;
	float fall = smoothstep(0.90, 0.55, fn.y); float run = smoothstep(0.9994, 0.985, fn.y);
	vec2 p = v_w.xz; vec2 flow = normalize(fn.xz + vec2(1e-4)) * run; vec2 n1 = texture(waves, p * 0.05 - flow * t * 0.05 + vec2(t * 0.006, t * 0.009)).xy * 2.0 - 1.0; vec2 n2 = texture(waves, p.yx * 0.013 + vec2(-t * 0.004, t * 0.003)).xy * 2.0 - 1.0;
	vec2 n = (n1 * 0.10 / (1.0 + dist * 0.01) + n2.yx * 0.05) * (1.0 + 2.0 * run); vec2 muv = map_uv(v_w); vec4 lm = texture(light_map, muv); v_sun = sun_at(lm.rgb, v_w);
	float depth = texture(water_map, muv).r * 4.0; vec3 body = mix(deep, shallow, exp(-depth * 1.5)) * (0.85 + 0.3 * texture(noise_tex, p * 0.003).r);
	vec2 side = vec2(-fn.z, fn.x); float across = dot(p, side / max(length(side), 0.01));
	float strands = texture(noise_tex, vec2(across * 0.21, v_w.y * 0.017 + t * 0.35)).g * 0.6 + texture(noise_tex, vec2(across * 0.55, v_w.y * 0.05 + t * 0.62)).b * 0.5;
	float rapids = smoothstep(0.50, 0.72, texture(noise_tex, p * 0.13 - flow * t * 0.16).g * 0.6 + texture(noise_tex, p * 0.31 - flow * t * 0.3).b * 0.45) * run * 0.75;
	float edge = smoothstep(0.5, 0.05, depth) * 0.25; float foam = clamp(max(max(rapids, edge), fall * mix(0.45, 1.0, smoothstep(0.30, 0.62, strands))), 0.0, 1.0);
	ALBEDO = mix(body, vec3(0.86, 0.91, 0.93), foam) * shade; NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(vec3(n.x, 1.0, -n.y), vec3(fn.x, 0.8, fn.z), fall)), 0.0)).xyz);
	ROUGHNESS = mix(0.14, 0.9, foam); SPECULAR = 0.28 * (1.0 - foam); AO = 1.0; FOG = dust_fog(v_w); if (lamps > 0.0) EMISSION = ALBEDO * texture(pool_map, muv).rgb * lamps;
}
void light() {
	float s = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0); DIFFUSE_LIGHT += (clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * 0.6 + 0.25) * s * LIGHT_COLOR / PI; vec3 h = normalize(VIEW + LIGHT); float nh = clamp(dot(NORMAL, h), 0.0, 1.0); float a = ROUGHNESS * ROUGHNESS + 0.012; float a2 = a * a; float d = nh * nh * (a2 - 1.0) + 1.0;
	SPECULAR_LIGHT += min(a2 / (PI * d * d) * (0.02 + 0.98 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0)) * 2.0, 1.6) * glint * s * LIGHT_COLOR / PI;
}
