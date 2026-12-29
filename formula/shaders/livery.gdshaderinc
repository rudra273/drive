// What is painted where on the Formula GP car: shared by the player's car and the rivals, so both wear the same livery.
// p: place on the car in metres (x right, y up, -z front), on: its normal, zone: 0 body, 1 wing ends, 2 accent parts, px: metres per pixel.
uniform sampler2D digit_tex : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D decal_tex : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float number = 16.0;

float word(vec2 q, vec2 size, vec2 cell, float px) { // q: metres from its middle, x to the reader's right, y up
	vec2 u = q / size + 0.5;
	if (min(min(u.x, u.y), min(1.0 - u.x, 1.0 - u.y)) <= 0.0) return 0.0;
	float t = textureLod(decal_tex, (cell + vec2(u.x, 1.0 - u.y)) * vec2(0.5, 0.25), clamp(log2(px * 512.0 / size.x), 0.0, 5.0)).r;
	return smoothstep(0.35, 0.65, t);
}

float digits(vec2 q, float h, float px) {
	float tens = floor(number / 10.0 + 0.01);
	float two = step(0.5, tens);
	float x = q.x / (h * 0.50) + 0.5 + 0.5 * two;
	float cell = two * step(1.0, x);
	float gx = x - cell;
	float v = 0.5 - q.y / h;
	if (gx <= 0.0 || gx >= 1.0 || v <= 0.02 || v >= 0.98) return 0.0;
	float dig = two > 0.5 && cell < 0.5 ? tens : number - tens * 10.0;
	return smoothstep(0.42, 0.58, textureLod(digit_tex, vec2((dig + 0.5 + (gx - 0.5) * 0.617) * 0.1, v), clamp(log2(px * 128.0 / h), 0.0, 4.0)).r);
}

// Slick tread, so that it is seen turning from behind: scuffed patches that stretch into streaks at speed. ang: 0..1 round the wheel, x: across it in metres.
float scuff(float ang, float x, float blur) {
	float row = x * 26.0 + 9.0;
	float n = mix(9.0, 3.0, blur);                                               // fewer and longer when fast
	float r0 = floor(row);
	float s = 0.0;
	for (int i = 0; i < 2; i++) {
		float r = r0 + float(i);
		float h = fract(sin(r * 12.9898) * 43758.547);
		float wave = 0.5 + 0.5 * sin(6.2831853 * (ang * floor(n) + h)) * (0.6 + 0.4 * sin(6.2831853 * (ang * 2.0 + h * 3.0)));
		s += smoothstep(0.55, 0.95, wave) * (1.0 - abs(row - r));
	}
	return s;
}

// rgb: colour; a: 1 where the bare carbon shows
vec4 livery(vec3 p, vec3 on, float zone, vec3 base, vec3 accent, float px) {
	float a = px * 0.8;
	float lum = dot(base, vec3(0.3, 0.6, 0.1));
	vec3 ink = lum > 0.22 ? vec3(0.015, 0.016, 0.02) : vec3(0.86);              // lettering that can be read on the base colour
	vec3 ink2 = dot(accent, vec3(0.3, 0.6, 0.1)) > 0.22 ? vec3(0.015, 0.016, 0.02) : vec3(0.86);
	float side = p.x < 0.0 ? 1.0 : -1.0;                                     // reads front to back on the left, back to front on the right
	float ax = abs(p.x);
	vec3 c = base;
	float bare = 0.0;
	if (zone < 0.5) {
		// bare carbon along the bottom, rising in a sweep over the tail
		float edge = p.z < 0.2 ? 0.225 + 0.08 * smoothstep(-0.4, -1.4, p.z) - 0.18 * smoothstep(-1.5, -2.25, p.z) : 0.225 + 0.16 * smoothstep(0.1, 1.9, p.z);
		bare = smoothstep(a, -a, p.y - edge);
		float line = p.y - edge - 0.020;
		float sweep = p.y - 0.30 - (p.z - 0.35) * 0.62;                        // accent colour over the back of the car, cut on a slant
		float back = smoothstep(-a, a, -sweep) * step(0.3, p.z);
		c = mix(c, accent, back);
		c = mix(c, accent, smoothstep(a, -a, abs(line) - 0.006));
		c = mix(c, mix(base, vec3(0.9), 0.85), smoothstep(a, -a, abs(sweep - 0.030) - 0.007) * step(0.3, p.z));
		// nose: accent tip and a spear that ends at the cockpit
		c = mix(c, accent, smoothstep(-a, a, -2.20 + ax * 1.4 - p.z));
		if (p.z < -0.52 && on.y > 0.3) c = mix(c, accent, smoothstep(a, -a, ax - 0.012 - 0.030 * smoothstep(-0.5, -2.2, p.z)) * (1.0 - bare));
		vec3 letter = back > 0.5 ? ink2 : ink;
		float t = 0.0;
		if (p.z < -1.0 && on.y > 0.55) {
			vec2 q = vec2(-p.x, p.z + 1.52);
			c = mix(c, base, smoothstep(a, -a, abs(q.y) - 0.150));
			t = digits(q * vec2(0.88, 1.0), 0.20, px); letter = ink;
		} else if (p.z < -0.75 && abs(on.x) > 0.55) t = word(vec2(side * (p.z + 1.20), p.y - 0.470), vec2(0.44, 0.085), vec2(1.0, 0.0), px);
		else if (ax > 0.40 && on.y < 0.80) t = word(vec2(side * (p.z + 0.02), p.y - 0.475), vec2(0.74, 0.125), vec2(0.0, 0.0), px);
		else if (ax < 0.30 && p.z > 0.4) t = word(vec2(side * (p.z - 0.745), p.y - 0.745), vec2(0.33, 0.070), vec2(0.0, 1.0), px);
		c = mix(c, letter, t);
		// panel joints and cooling slots
		float gap = min(min(abs(p.z + 1.78), abs(p.z + 0.66) + step(0.3, ax)), abs(p.z - 0.62));
		if (on.y > 0.45 && p.z > 0.42 && p.z < 1.02 && ax > 0.27 && ax < 0.50 - (p.z - 0.42) * 0.22) gap = min(gap, abs(fract((p.z + ax * 0.5) * 18.0) - 0.5) / 18.0 - 0.008);
		float w = max(0.0015, px * 0.7);
		c *= 1.0 - 0.80 * smoothstep(w + px, w - px, gap) * min(1.0, 0.003 / px);
	} else if (zone < 1.5) {
		side = on.x < 0.0 ? 1.0 : -1.0;                                      // readable on both faces
		if (p.z > 1.5) { // rear wing ends
			c = mix(base, accent, smoothstep(-a, a, 0.60 - p.y + (p.z - 2.2) * 0.35));
			if (abs(on.x) > 0.6) c = mix(c, ink, word(vec2(side * (p.z - 2.225), p.y - 0.815), vec2(0.36, 0.105), vec2(1.0, 0.0), px));
		} else if (abs(on.x) > 0.6) c = mix(c, ink, word(vec2(side * (p.z + 2.27), p.y - 0.155), vec2(0.26, 0.055), vec2(1.0, 1.0), px));
	} else {
		c = accent;
		if (p.z > 2.2) c = mix(c, ink2, word(vec2(p.x, p.y - 0.868), vec2(0.62, 0.070), vec2(0.0, 0.0), px) * step(0.0, on.z)); // flap, for whoever follows
		else if (p.z > 0.7 && ax < 0.02 && abs(on.x) > 0.7) c = mix(c, ink2, digits(vec2(side * (p.z - 1.64), p.y - 0.775) , 0.165, px));
	}
	return vec4(c, bare);
}
