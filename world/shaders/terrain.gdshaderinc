render_mode specular_disabled;
#include "common.gdshaderinc"
uniform sampler2D macro_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D control_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2DArray ground : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 v_w;
varying vec3 v_n;
varying float v_sun;
#ifdef FAR
varying float v_wall; // 1 on and right beside cliffs: they are one coarse cell wide, so the vertex normals miss them
#endif
// Rock faces: the noise is read along the face (side, height) instead of from above, which only gives vertical smears.
// x: slow, wide reads make beds; y: fast, tall reads make cracks. Near and far terrain use the same bands, so they match.
const vec2 BED = vec2(0.0032, 0.024);
const vec2 CRACK = vec2(0.021, 0.0046);
void vertex() {
	v_n = NORMAL;
#ifdef FAR
	// Broken outline for distant cliffs: moves only steep vertices, and only far away, so nothing pops or cracks.
	vec3 w0 = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wall = smoothstep(0.08, 0.32, textureLod(control_tex, map_uv(w0), 3.0).r);
	float j = max(smoothstep(0.95, 0.7, NORMAL.y), v_wall) * smoothstep(220.0, 480.0, distance(w0.xz, cam_pos.xz)) * step(1.0, w0.y);
	float h = hash12(floor(w0.xz * 0.25 + 0.5));
	VERTEX += vec3(NORMAL.x, 0.0, NORMAL.z) * (j * 9.0 * (h - 0.35));
	VERTEX.y += j * 7.0 * (fract(h * 7.31) - 0.5);
#endif
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	TANGENT = normalize(vec3(NORMAL.y, -NORMAL.x, 0.0));
	BINORMAL = cross(NORMAL, TANGENT);
}
// x: overall tone, y: crack darkness
float rock_tone(float bed, float crack) {
	return mix(0.80, 1.18, smoothstep(0.22, 0.78, bed)) * mix(0.74, 1.08, smoothstep(0.22, 0.58, crack));
}
void fragment() {
	vec2 muv = map_uv(v_w);
	vec3 wn = normalize(v_n);
	vec3 dx = dFdx(v_w); vec3 dy = dFdy(v_w);
	float steep = smoothstep(0.80, 0.62, wn.y);
#ifdef FAR
	steep = max(steep, v_wall);
#endif
	// distance along the face; the sign keeps it from collapsing on faces that look north-east or south-west
	float sg = wn.x * wn.z > 0.0 ? -1.0 : 1.0;
	vec2 sp = vec2(v_w.x + sg * v_w.z, v_w.y); vec2 sx = vec2(dx.x + sg * dx.z, dx.y); vec2 sy = vec2(dy.x + sg * dy.z, dy.y);
	vec3 col = texture(macro_tex, muv, steep * 3.0).rgb;
	vec3 sh = texture(shadow_map, muv).rgb;
	float dist = length(v_w - cam_pos);
	v_sun = baked_sun(sh, dist);
#ifdef FAR
	if (steep > 0.01) {
		float bed = textureGrad(noise_tex, sp * BED, sx * BED, sy * BED).g;
		float crack = textureGrad(noise_tex, sp * CRACK, sx * CRACK, sy * CRACK).g;
		float bare = max(v_wall, 0.8 * smoothstep(0.17, 0.07, col.g - col.b)); // grassy slopes stay grassy
		col = mix(col, vec3(0.47, 0.45, 0.41), 0.55 * v_wall * smoothstep(0.35, 0.65, crack + 0.25 * bed)); // bare patches in the grassy brink
		col *= mix(1.0, rock_tone(bed, crack), steep * bare);
	}
#else
	vec4 ctl = texture(control_tex, muv);
	vec3 n = normalize(cross(dy, dx));
	float sh_w = COLOR.a > 0.5 ? 0.0 : COLOR.r; // terrain chunks carry no colour (reads as white)
	float gr = clamp(sh_w * 1.25 - 0.15 + (texture(noise_tex, v_w.xz * 0.11).g - 0.5) * 0.9 * step(0.02, sh_w), 0.0, 1.0);
	col = mix(col, vec3(0.405, 0.375, 0.325), gr * 0.85);
	float rock = ctl.r * (1.0 - gr);
	float grav = max(ctl.g, gr);
	float sand = ctl.b;
	float ov = rock; float id = 2.0; float sc = 0.15;
	if (grav > ov) { ov = grav; id = 3.0; sc = 0.42; }
	if (sand > ov) { ov = sand; id = 4.0; sc = 0.33; }
	vec2 p = v_w.xz; vec2 gx = dx.xz; vec2 gy = dy.xz;
#ifdef LOW
	vec3 an = abs(n);
#else
	vec3 an = abs(wn); // smooth normal: the blend below needs it to vary across the face
#endif
	if (id < 2.5 && an.y < 0.74) {
		if (an.x > an.z) { p = vec2(v_w.z, -v_w.y); gx = vec2(dx.z, -dx.y); gy = vec2(dy.z, -dy.y); }
		else { p = vec2(v_w.x, -v_w.y); gx = vec2(dx.x, -dx.y); gy = vec2(dy.x, -dy.y); }
	}
	vec4 o = textureGrad(ground, vec3(p * sc, id), gx * sc, gy * sc);
#ifndef LOW
	if (id < 2.5 && an.y < 0.74) { // narrow blend where the two side directions meet, so no seam shows
		float w = 0.5 - 0.5 * smoothstep(0.0, 0.16, abs(an.x - an.z));
		if (w > 0.01) {
			bool zx = an.x > an.z;
			vec2 p2 = zx ? vec2(v_w.x, -v_w.y) : vec2(v_w.z, -v_w.y);
			vec2 g2x = zx ? vec2(dx.x, -dx.y) : vec2(dx.z, -dx.y); vec2 g2y = zx ? vec2(dy.x, -dy.y) : vec2(dy.z, -dy.y);
			o = mix(o, textureGrad(ground, vec3(p2 * sc, id), g2x * sc, g2y * sc), w);
		}
	}
#endif
	vec4 a = texture(ground, vec3(v_w.xz * 0.21, 0.0));
#ifndef LOW
	vec4 b = texture(ground, vec3(v_w.xz * 0.27, 1.0));
	a = mix(a, b, smoothstep(0.25, 0.75, ctl.a + (b.a - a.a) * 0.6));
	if (id < 2.5) { float k = 0.27; o = mix(o, textureGrad(ground, vec3(p * sc * k + 0.37, id), gx * sc * k, gy * sc * k), 0.45); }
#endif
	float t = clamp((ov - 0.5) * 2.2 + 0.5 + (o.a - a.a) * 1.6, 0.0, 1.0) * step(0.03, ov);
	vec3 det = mix(a.rgb, o.rgb, t) * DET;
	// fine tiles fade out before they can shimmer into stripes; a slow irregular tone takes over
	// on steep faces the same two reads give beds and cracks; both effects are zero where the direction changes
	bool face = wn.y < 0.80;
	float flat_k = smoothstep(0.80, 0.90, wn.y);
	vec2 bs = face ? BED : vec2(0.0125); vec2 cs = face ? CRACK : vec2(0.071);
	if (!face) { sp = v_w.xz; sx = dx.xz; sy = dy.xz; }
	float big = textureGrad(noise_tex, sp * bs, sx * bs, sy * bs).g;
	float mid = textureGrad(noise_tex, sp * cs, sx * cs, sy * cs).g;
	col *= mix(det, vec3(1.0), max(0.10, smoothstep(35.0, 150.0, dist) * (1.0 - 0.6 * t)));
	col *= face ? mix(1.0, rock_tone(big, mid), steep * (0.4 + 0.6 * rock) * mix(0.55, 1.0, smoothstep(40.0, 200.0, dist))) : mix(1.0, mix(0.84, 1.14, big) * mix(0.90, 1.10, mid), flat_k);
#ifdef HIGH
	vec3 na = texture(ground_n, vec3(v_w.xz * 0.21, 0.0)).xyz;
	vec3 no = textureGrad(ground_n, vec3(p * sc, id), gx * sc, gy * sc).xyz;
	NORMAL_MAP = mix(na, no, t);
	NORMAL_MAP_DEPTH = mix(0.8, 1.5, t) * (1.0 - smoothstep(30.0, 120.0, dist) * 0.9);
#endif
#endif
	ALBEDO = col;
	AO = sqrt(sh.b);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	FOG = air_fog(v_w, CAMERA_POSITION_WORLD);
}
void light() {
	DIFFUSE_LIGHT += lam(clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * v_sun * LIGHT_COLOR / PI;
}
