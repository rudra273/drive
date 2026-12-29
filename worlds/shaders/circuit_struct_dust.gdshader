shader_type spatial;
// Buildings of the race track. As struct.gdshaderinc, with more surfaces. UV in metres unless said otherwise. COLOR: rgb tint, a: 1 outside.
// UV2.x: 0..9 ground texture layer, 10 clean painted panel, 11 seats with people (u metres, v rows), 12 lettered board (u 0..1, v word number + 0..1 from the top), 13 windows. UV2.y: self-light
#define DUST
#include "ow_common.gdshaderinc"
uniform sampler2DArray ground : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D board_tex : filter_linear_mipmap_anisotropic, repeat_disable;
varying vec3 v_w; varying float v_sun;
void vertex() { v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec4 lm = texture(light_map, map_uv(v_w)); float ind = 1.0 - COLOR.a; v_sun = sun_at(lm.rgb, v_w) * COLOR.a;
	float kind = floor(UV2.x + 0.5); vec3 c; float rough = 0.9; float spec = 0.25; float glow = UV2.y; vec3 lit = COLOR.rgb;
	vec2 fw = fwidth(UV) + 1e-4; float n = texture(noise_tex, vec2(UV.x * 0.13, UV.y * 0.5)).r;
	if (kind < 9.5) { c = texture(ground, vec3(UV * 0.33, kind)).rgb * DET * COLOR.rgb * mix(0.82, 1.10, n); }
	else if (kind < 10.5) { c = COLOR.rgb * mix(0.93, 1.04, texture(noise_tex, UV * 0.021).g); rough = 0.55; spec = 0.4; }
	else if (kind < 11.5) {
		vec2 g = vec2(UV.x / 0.56, UV.y); vec2 id = floor(g); vec2 f = fract(g); float h = hash12(id + 17.0); float h2 = hash12(id.yx + 5.3); float h3 = hash12(id + 41.7);
		vec3 shirt = h2 < 0.30 ? COLOR.rgb : h2 < 0.52 ? vec3(0.86, 0.85, 0.82) : h2 < 0.66 ? vec3(0.13, 0.14, 0.18) : 0.44 + 0.34 * cos(6.2832 * (h3 + vec3(0.0, 0.33, 0.67)));
		vec3 skin = mix(vec3(0.38, 0.25, 0.18), vec3(0.84, 0.64, 0.51), h3); vec3 hair = h > 0.45 ? skin * 0.35 : shirt;
		float there = step(h, 0.90); float sway = (h3 - 0.5) * 0.12; vec3 seat = COLOR.rgb * mix(0.55, 0.95, smoothstep(0.0, 0.55, f.y)) * step(f.y, 0.40) + vec3(0.17) * step(0.40, f.y);
		vec2 b = vec2((f.x - 0.5 - sway) / 0.47, (f.y - 0.12) / 0.56); b *= b; vec2 hd = vec2((f.x - 0.5 - sway) * 0.56, (f.y - 0.74) * 0.75) / 0.115;
		float soft = clamp(fw.y * 2.0, 0.05, 0.8); vec3 p = seat; p = mix(p, shirt * mix(0.70, 1.0, f.y * 1.6), there * smoothstep(1.0 + soft, 1.0 - soft, dot(b, b))); p = mix(p, hd.y > 0.25 ? hair : skin, there * smoothstep(1.0 + soft, 1.0 - soft, dot(hd, hd)));
		float far = smoothstep(0.35, 0.95, max(fw.x / 0.56, fw.y)); float bl = texture(noise_tex, UV * vec2(0.09, 0.11)).g; // people melt into speckles, then into one tone
		c = mix(p, mix(COLOR.rgb, vec3(0.40, 0.38, 0.38), 0.72) * mix(0.62, 1.10, bl), far) ;
	} else if (kind < 12.5) {
		float t = texture(board_tex, vec2(UV.x, UV.y / 8.0)).r; float lum = dot(COLOR.rgb, vec3(0.3, 0.55, 0.15));
		c = mix(COLOR.rgb, lum > 0.5 ? vec3(0.07, 0.08, 0.11) : vec3(0.95), smoothstep(0.35, 0.65, t)); rough = 0.5; spec = 0.4; lit = c;
	} else {
		vec2 g = UV / vec2(1.7, 1.55); vec2 q = min(fract(g), 1.0 - fract(g)) * vec2(1.7, 1.55); float bar = 1.0 - smoothstep(0.035, 0.035 + max(fw.x, fw.y), min(q.x, q.y)) * (1.0 - smoothstep(0.5, 1.6, max(fw.x, fw.y)));
		vec3 r = reflect(normalize(v_w - cam_pos), normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz)); float sky = smoothstep(-0.05, 0.35, r.y + (n - 0.5) * 0.10);
		c = mix(COLOR.rgb * 0.55, COLOR.rgb * 0.7 + dust_col * 0.42, sky); c = mix(c, vec3(0.10, 0.11, 0.12), bar * 0.8); rough = 0.25; spec = 0.6;
		glow = max(glow, lamps * 0.75 * step(0.35, hash12(floor(g) + 3.0)) * (1.0 - bar)); lit = mix(COLOR.rgb, vec3(1.0, 0.80, 0.50), step(0.01, lamps));
	}
	ALBEDO = c; ROUGHNESS = rough; SPECULAR = spec; AO = mix(mix(lm.a, 1.0, 0.4), 0.35, ind);
	EMISSION = c * vec3(1.0, 0.86, 0.62) * ind * 0.75 + lit * glow + c * texture(pool_map, map_uv(v_w)).rgb * lamps * COLOR.a;
	FOG = dust_fog(v_w);
}
void light() { DIFFUSE_LIGHT += LAM(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? v_sun : 1.0) * LIGHT_COLOR / PI; }
