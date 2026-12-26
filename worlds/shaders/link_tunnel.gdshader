shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, specular_disabled;
// The tunnel between two worlds. Nothing in here may depend on the world, or the change from one to the other shows:
// no sun, no sky, no fog, no baked maps. The only exception is `day`, the daylight in the first 95 m, which cannot be seen from the swap line.
// UV: metres across, metres from the swap line. UV2: part (0 road, 1 pavement, 2 wall and roof, 3 closed end), height above the floor. COLOR.a: daylight. TANGENT: along the tunnel.
uniform sampler2DArray ground : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 day = vec3(0.6);
uniform float side_ = 1.0; // -1 in the one of the two linked tunnels that counts from the other end
uniform float gloss = 1.0; // reflections of the lamps in the road, 0 on Low
const float DET = 1.88;
const float GAP = 12.0;  // lamp spacing
const vec2 LAMP = vec2(2.7, 5.75); // across, height
varying vec3 v_t; varying vec3 v_n; varying vec3 v_w;
void vertex() { v_t = (MODEL_MATRIX * vec4(TANGENT, 0.0)).xyz; v_n = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz; v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float stripe(float d, float h, float fw) { return clamp((h - abs(d)) / fw + 0.5, 0.0, 1.0) * min(1.0, 2.0 * h / fw); }
void fragment() {
	int part = int(UV2.x + 0.5); float s = UV.y; float u = UV.x; float h = UV2.y;
	vec4 nz = texture(noise_tex, vec2(u, s) * 0.021); vec4 nf = texture(noise_tex, vec2(u, s) * vec2(0.11, 0.043));
	float fs = fwidth(s) + 0.004; float fu = fwidth(u) + 0.004;
	vec3 col; float lamp = 0.0; vec3 n = normalize(v_n); vec3 along = normalize(v_t) * side_; vec3 right = cross(along, vec3(0.0, 1.0, 0.0));
	float nr = dot(n, right); // the normal across the tunnel
	if (part == 0) {
		col = texture(asphalt, vec2(u, s) * 0.25).rgb * vec3(0.70, 0.705, 0.72); col *= mix(0.88, 1.10, nz.r) * mix(0.95, 1.05, nf.r);
		float wp = exp(-pow((abs(abs(u) - 1.9) - 0.78) / 0.34, 2.0)); col *= 1.0 - 0.14 * wp;
		float wear = smoothstep(0.10, 0.36, nf.b * 0.7 + 0.12);
		float edge = stripe(abs(u) - 3.58, 0.075, fu); float dash = clamp((1.5 - abs(mod(s + 4.5, 9.0) - 4.5)) / fs + 0.5, 0.0, 1.0);
		dash = mix(dash, 0.333, clamp(fs * 0.25, 0.0, 1.0));
		col = mix(col, vec3(0.80, 0.80, 0.775), max(edge, stripe(u, 0.06, fu) * dash) * wear * 0.92);
	} else {
		vec3 c = texture(ground, vec3(vec2(s, part == 2 ? u : u + 0.5) * 0.33, 6.0)).rgb * DET;
		float joint = stripe(mod(s + 4.0, 8.0) - 4.0, 0.02, fs); // poured in 8 m lengths
		if (part == 1) { col = c * vec3(0.60, 0.595, 0.58) * mix(0.85, 1.05, nz.g); col = mix(col, vec3(0.72, 0.70, 0.62), step(h, 0.137) * 0.55); }
		else {
			col = c * vec3(0.62, 0.61, 0.58) * mix(0.78, 1.12, nz.g);
			float tile = smoothstep(2.72, 2.68, h); // light cladding up to 2.7 m with a dark band on top
			vec2 g = abs(fract(vec2(s, h) / vec2(1.2, 0.9)) - 0.5); float seam = max(stripe(0.5 - g.x, 0.006, fs / 1.2), stripe(0.5 - g.y, 0.008, fwidth(h) / 0.9 + 0.002));
			vec3 pan = vec3(0.70, 0.71, 0.69) * mix(0.90, 1.05, nz.r) * mix(0.72, 1.0, smoothstep(0.1, 1.3, h + (nf.g - 0.5) * 0.8)) * (1.0 - 0.35 * seam);
			col = mix(col, pan, tile); col = mix(col, vec3(0.10, 0.22, 0.20), stripe(h - 2.60, 0.10, fwidth(h) + 0.002)); col *= 1.0 - 0.45 * joint * (1.0 - tile);
			if (part == 3) { col = c * vec3(0.55); float b = step(0.5, fract((u + abs(h - 1.6)) * 0.55)); if (h > 0.6 && h < 2.6) col = mix(vec3(0.72, 0.12, 0.08), vec3(0.82), b); }
			// lamp boxes under the roof: 1.8 m long, one row each side
			float side = abs(nr); float row = stripe(side - 0.60, 0.05, fwidth(side) + 0.001) * step(4.0, h);
			lamp = row * mix(clamp((0.9 - abs(mod(s + 6.0, GAP) - 6.0)) / fs + 0.5, 0.0, 1.0), 0.15, clamp(fs * 0.12, 0.0, 1.0));
		}
	}
	// light of the nearest lamps on both sides, plus what the walls throw back
	float sum = 0.0;
	float x = part == 2 ? -nr * 4.95 : u;
	for (int i = -1; i <= 1; i++) {
		float ds = mod(s + 6.0, GAP) - 6.0 + float(i) * GAP;
		for (int k = 0; k < 2; k++) {
			vec3 d = vec3((k == 0 ? LAMP.x : -LAMP.x) - x, LAMP.y - h, ds); float r2 = dot(d, d) + 0.35;
			float c = part >= 2 ? max((nr * d.x + n.y * d.y) / sqrt(r2), 0.12) : max(d.y / sqrt(r2), 0.0); sum += c / r2 * max(d.y + 0.6, 0.0) * 0.9;
		}
	}
	vec3 lit = vec3(1.0, 0.86, 0.62) * (0.36 + 1.5 * sum / (1.0 + 0.6 * sum));
	float dk = COLOR.a * COLOR.a * COLOR.a;
	vec3 e = col * (lit + day * dk);
	e = mix(e, vec3(1.0, 0.90, 0.68) * 1.5, lamp);
	if (part == 0 && gloss > 0.0) { // the lamps mirrored in the worn asphalt
		vec3 vd = normalize(v_w - CAMERA_POSITION_WORLD); float up = max(-vd.y, 0.02); float t = (LAMP.y) / up;
		if (t < 90.0) {
			float hs = s + dot(vd, along) * t; float hu = abs(u + dot(vd, right) * t);
			float bl = 0.35 + t * 0.022; float fr = 0.04 + 0.96 * pow(1.0 - up, 5.0);
			float m = exp(-pow((hu - LAMP.x) / bl, 2.0)) / (0.6 + bl) * mix(clamp((0.9 - abs(mod(hs + 6.0, GAP) - 6.0)) / (bl * 3.0) + 0.5, 0.0, 1.0), 0.2, clamp(t / 90.0, 0.0, 1.0));
			e += vec3(1.0, 0.88, 0.64) * m * fr * 0.55 * mix(0.5, 1.0, nf.g) * gloss;
		}
	}
	ALBEDO = col; EMISSION = e; ROUGHNESS = 1.0; METALLIC = 0.0; SPECULAR = 0.0;
}
void light() { if (!LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI; } // headlights only
