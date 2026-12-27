// One material for all buildings. Two or three texture reads: colour, mask, and the room behind the glass (near only).
// UV: continuous cell coordinates (one cell = one bay x one floor). UV2.x = first cell in the atlas + 64 * (variants - 1),
// UV2.y = kind + 16 * face. COLOR.rgb shade, COLOR.a how much of the building tint is taken.
// Seed: INSTANCE_CUSTOM.x (MultiMesh), or CUSTOM0.x (merged meshes), or the building position when both are 0.
#include "kit.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mask : filter_linear_mipmap, repeat_disable;
varying flat vec4 v_t;     // cell index, variants, kind, face
varying flat float v_seed;
varying vec3 v_tint;
varying float v_flood;
varying vec3 v_w;
varying vec3 v_n;
varying float v_h;
const vec3 TINT[8] = { vec3(1.0), vec3(1.16, 1.12, 1.02), vec3(0.80, 0.80, 0.82), vec3(1.06, 0.94, 0.82), vec3(0.86, 0.96, 1.06), vec3(1.12, 1.30, 1.34), vec3(0.92, 0.80, 0.74), vec3(0.98, 1.06, 0.94) };
const int ROOM_OF_SIGN[16] = { 0, 2, 1, 2, 0, 3, 2, 0, 0, 1, 2, 1, 1, 0, 2, 1 };
const vec3 ROOM_MEAN[8] = { vec3(0.36, 0.24, 0.16), vec3(0.62, 0.59, 0.54), vec3(0.60, 0.62, 0.60), vec3(0.36, 0.27, 0.20), vec3(0.56, 0.60, 0.62), vec3(0.54, 0.46, 0.36), vec3(0.50, 0.38, 0.28), vec3(0.34, 0.33, 0.30) };

void vertex() {
	float s = INSTANCE_CUSTOM.x + CUSTOM0.x;
	vec3 o = MODEL_MATRIX[3].xyz;
	v_seed = (floor((s > 0.0001 ? s : h12(floor(o.xz * 0.5 + 0.5))) * 256.0 + 0.5) + 2.0) * 0.379;   // in steps: instance data is half precision
	float a = floor(UV2.x + 0.5), b = floor(UV2.y + 0.5);
	v_t = vec4(mod(a, 64.0), floor(a / 64.0) + 1.0, mod(b, 16.0), floor(b / 16.0));
	vec3 t = TINT[int(h12(vec2(v_seed, 3.7)) * 7.99)] * (0.92 + 0.16 * h12(vec2(v_seed, 9.1)));
	v_flood = v_t.z == 9.0 ? COLOR.a : 0.0;
	v_tint = COLOR.rgb * mix(vec3(1.0), t, v_t.z == 9.0 ? 0.0 : COLOR.a);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	v_h = VERTEX.y;
}

void fragment() {
	float kind = v_t.z;
	vec2 cell = floor(UV), f = UV - cell;
	vec2 gx = dFdx(UV), gy = dFdy(UV);
	float px = max(length(gx), length(gy));                  // cells per pixel
	float h = h12(cell + vec2(v_t.w * 17.0 + v_seed, v_seed * 1.7));
	float h2 = h12(cell.yx * 1.3 + vec2(v_seed * 2.3, v_t.w * 7.0 + 5.0));
	float first = v_t.x, pick = floor(h * v_t.y * 0.9999);
	vec2 size = vec2(0.125);
	bool shop = kind == 2.0;
	float shut = 0.0;
	if (shop) { pick = h < 0.32 ? 0.0 : (h < 0.64 ? 2.0 : (h < 0.92 ? 4.0 : 6.0)); size.x = 0.25; shut = step(5.0, pick); }
	vec2 base = vec2(mod(first, 8.0) + pick, floor(first * 0.125)) * 0.125;
	float sh = mod(floor(h12(vec2(v_seed * 1.9, v_t.w)) * 15.99) + cell.x * 5.0, 16.0);                             // the fascia and the shop below share this
	if (kind == 3.0) { size = vec2(0.25, 0.03125); base = vec2(mod(sh, 4.0) * 0.25, 0.875 + floor(sh * 0.25) * 0.03125); }
	vec2 g = 1.0 / vec2(1200.0, 2048.0);
	vec2 lx = gx * size, ly = gy * size;
	float lim = 0.0098 / max(max(length(lx), length(ly)), 1e-6);  // never blur across neighbouring cells
	lx *= min(lim, 1.0); ly *= min(lim, 1.0);
	vec2 q = base + clamp(vec2(f.x, 1.0 - f.y), vec2(0.004), vec2(0.996)) * size;
	vec3 c = textureGrad(atlas, q, lx, ly).rgb;
	vec3 m = kind == 0.0 || kind == 9.0 || kind == 6.0 ? vec3(0.0) : textureGrad(mask, q, lx, ly).rgb;
	vec3 V = normalize(v_w - CAMERA_POSITION_WORLD);
	vec3 N = normalize(v_n);
	vec3 emi = vec3(0.0), alb = c * mix(v_tint, vec3(1.0), m.r);
	float wall_l = lamp_wall(v_h, v_w);
	if (kind == 6.0) { alb = vec3(0.02); emi = COLOR.rgb * (0.12 + 1.5 * lamps); }
	else if (kind == 3.0) { emi = c * m.g * (0.10 + 1.05 * lamps); }
	else if (m.r > 0.01 || kind == 4.0) {
		// ---- which windows are on, and in which colour
		float on, room, lum = 0.65 + 0.55 * h2;
		vec3 lc;
		float b1 = h12(vec2(v_seed, 1.3)), b2 = h12(vec2(v_seed, 6.1));
		if (kind == 4.0 || kind == 8.0) {
			float fl = h12(vec2(cell.y * 1.7 + v_seed, v_seed)), zone = h12(vec2(floor(cell.x / 3.0) + v_t.w * 9.0, cell.y + v_seed));
			on = max(step(fl, 0.18 + 0.20 * b1) * step(h, 0.86), step(zone, 0.18 + 0.22 * b1) * step(h, 0.8));
			float avg = 0.32 + 0.24 * b1; on = mix(on, avg, smoothstep(0.7, 2.0, px));
			lc = mix(vec3(0.86, 0.95, 1.0), vec3(1.0, 0.90, 0.74), step(0.55, b2) * 0.9 + 0.1 * fl); room = 4.0;
		} else if (kind == 1.0) {
			float p = 0.27 + 0.27 * b1; on = mix(step(h2, p), p, smoothstep(0.7, 2.0, px)); lum = 0.55 + 0.75 * fract(h * 7.3);
			float k = fract(h * 13.7);
			lc = k < 0.45 ? vec3(1.0, 0.80, 0.54) : (k < 0.75 ? vec3(1.0, 0.91, 0.76) : (k < 0.91 ? vec3(1.0, 0.68, 0.38) : vec3(0.58, 0.74, 1.0)));
			room = b2 < 0.7 ? 6.0 : (fract(h * 5.1) < 0.6 ? 4.0 : 6.0);
		} else if (shop) { on = 1.0 - shut * 0.85; lc = vec3(1.0, 0.95, 0.88); lum = 0.92 + 0.25 * h; room = float(ROOM_OF_SIGN[int(sh)]);
		} else if (kind == 5.0) { on = 0.8; lc = vec3(1.0, 0.95, 0.80); lum = 1.9; room = 7.0;
		} else { on = 0.95; lc = vec3(1.0, 0.92, 0.78); lum = 1.0; room = 5.0; }
		// ---- the room, box-projected so that it moves behind the glass
		vec3 rm = ROOM_MEAN[int(room)];
		if (m.b > 0.05 && px < 0.12) {
			vec3 R = vec3(N.z, 0.0, -N.x);                    // right, seen from outside
			vec3 d = vec3(dot(V, R), V.y, max(-dot(V, N), 0.02)) / (shop || kind == 5.0 ? vec3(6.0, 3.6, 6.5) : vec3(3.2, 3.4, 4.2));
			d.xy += vec2(lessThan(abs(d.xy), vec2(1e-5))) * 1e-5;
			vec2 tt = (step(vec2(0.0), d.xy) - f) / d.xy;
			float t = min(min(tt.x, tt.y), 1.0 / d.z);
			vec3 hit = vec3(f, 0.0) + d * t;
			vec2 rq = clamp((hit.xy - 0.5) / (1.0 + 0.6 * hit.z) + 0.5, vec2(0.01), vec2(0.99));
			if (h2 > 0.5 && !shop) rq.x = 1.0 - rq.x;
			rm = mix(textureGrad(atlas, vec2((room + rq.x) * 0.125, (1.0 - rq.y) * 0.125), gx * 0.125, gy * 0.125).rgb, rm, smoothstep(0.07, 0.12, px));
		}
		float open_day = shop || kind == 7.0 || kind == 5.0 ? 0.42 * on : 0.10;
		float inside = max(lamps * max(on * lum, 0.035), open_day * (1.0 - lamps));
		emi = m.r * lc * inside * mix(c * 0.95, rm * rm * 0.75 + rm * 0.60, m.b);
		// ---- glass: sky, skyline and lit street reflected, panes slightly out of true
		float gl = kind == 4.0 ? max(m.r, 0.75) : m.r;
		vec2 pane = cell + step(0.5, f);
		vec3 Rf = reflect(V, normalize(N + (vec3(h12(pane + v_seed), h12(pane.yx + v_seed + 4.0), h12(pane + 9.0)) - 0.5) * (kind == 4.0 ? 0.035 : 0.05)));
		float ct = clamp(-dot(V, N), 0.0, 1.0), fr = pow(1.0 - ct, 4.0);
		float az = (Rf.x / (abs(Rf.x) + abs(Rf.z) + 1e-4) + (Rf.z > 0.0 ? 3.0 : 0.0)) * 9.0;
		vec3 refl = mix(sky_hor, sky_top, sqrt(clamp(Rf.y, 0.0, 1.0)));
		float sk = 0.05 + 0.42 * h12(vec2(floor(az), 2.0)) * h12(vec2(floor(az), 8.0));
		float under = smoothstep(sk + 0.012, sk - 0.012, Rf.y);
		vec3 bld = mix(sky_hor * 0.42, vec3(0.035, 0.04, 0.055), lamps);
#ifndef KIT_LOW
		vec2 wq = vec2(az * 7.0, Rf.y * 46.0);
		bld += lamps * vec3(0.62, 0.46, 0.28) * step(0.80, h12(floor(wq))) * step(0.25, fract(wq.x)) * step(0.35, fract(wq.y)) * step(0.06, Rf.y) * (shop || kind == 7.0 || kind == 5.0 ? 0.0 : 1.0) * smoothstep(0.06, 0.02, px);
#endif
		bld += lamps * lamp_col * 0.40 * exp(-abs(Rf.y) * 16.0);
		refl = mix(refl, bld, under);
		float k = gl * mix(kind == 4.0 ? 0.34 : 0.13, 0.92, fr) * (kind == 5.0 ? 0.0 : 1.0);
		emi = emi * (1.0 - k) + refl * k;
		alb *= 1.0 - max(k, gl * 0.35);
	}
	emi += c * m.g * vec3(1.0, 0.88, 0.70) * 1.5 * lamps * (kind == 3.0 ? 0.0 : 1.0);
	emi += alb * lamps * (night_amb * 3.0 + lamp_col * wall_l * 0.62);
	emi += c * v_tint * v_flood * lamps * vec3(1.0, 0.80, 0.55);
	ALBEDO = alb; EMISSION = emi; ROUGHNESS = 0.85; SPECULAR = 0.0; METALLIC = 0.0; FOG = kit_fog(v_w, CAMERA_POSITION_WORLD);
}
void light() { DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI; }
