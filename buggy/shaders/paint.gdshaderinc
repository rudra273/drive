// Sun-bleached paint: chips down to primer and rust along edges and sills, scratches, stripes and a race number.
// tex_body says where edges, shut lines and rust are (both sides share it), tex_wear breaks them up. FULL is medium/high.
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
uniform sampler2D body_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D wear_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D digit_tex : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec3 base_color : source_color = vec3(0.2, 0.45, 0.45);
uniform vec3 second_color : source_color = vec3(0.8, 0.75, 0.6);
uniform vec3 primer : source_color = vec3(0.45, 0.42, 0.38);
uniform vec3 number_color : source_color = vec3(0.85, 0.82, 0.74);
uniform float wear = 0.6;       // how far chips and rust have spread
uniform float fade = 0.5;       // bleaching of what faces the sky
uniform float gloss = 0.5;      // what is left of the lacquer
uniform float scratch = 0.6;
uniform int pattern = 1;        // 0 plain, 1 twin stripes, 2 light flanks, 3 slash, 4 dark bonnet and roof
uniform float number = 27.0;
varying vec3 opos;
varying float ao_v;
varying float vw;
varying float lie;
varying float up;
varying vec3 onrm;
varying float dust_k;

void vertex() {
	opos = VERTEX;
	ao_v = COLOR.r;
	vw = COLOR.g;
	up = max(NORMAL.y, 0.0);
	onrm = NORMAL;
	lie = dirt_lie(VERTEX, NORMAL);
}

float line(float d, float a) { return smoothstep(-a, a, d); }

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 body = texture(body_tex, vec2(UV.x, 1.0 - UV.y)).rgb;
	vec3 an = abs(onrm);
	vec2 q = an.y > max(an.x, an.z) ? vec2(opos.z, opos.x + 0.4) : an.z > an.x ? vec2(opos.x + 0.3, opos.y) : vec2(opos.z + sign(opos.x) * 0.37, opos.y);
	vec3 w = texture(wear_tex, q * 0.55).rgb;
	float a = max(length(vec2(dFdx(opos.x), dFdy(opos.x))), length(vec2(dFdx(opos.z), dFdy(opos.z)))) + 0.001;
	float ax = abs(opos.x);
	// ---- second colour
	float s = 0.0;
	if (pattern == 1) s = line(ax - 0.055, a) * line(0.235 - ax, a) * step(0.95, opos.y);
	else if (pattern == 2) s = line(0.90 + 0.10 * sin(opos.z * 1.1 + 0.6) - opos.y, a);
	else if (pattern == 3) { float d = opos.z + opos.y * 0.75; s = max(line(d - 0.95, a) * line(1.42 - d, a), line(d - 1.50, a) * line(1.60 - d, a)); }
	else if (pattern == 4) s = line(0.60 - ax + max(-opos.z, 0.0) * 0.03, a) * step(1.10, opos.y) * step(opos.z, 0.95);
	vec3 col = mix(base_color, second_color, s * smoothstep(0.10, 0.22, w.r + 0.2 * w.b));
	// ---- number on a round field on the doors
	vec2 d = vec2(opos.z * -sign(opos.x) - 0.02 * sign(opos.x), opos.y - 0.80);
	if (ax > 0.70 && abs(d.x) < 0.25 && abs(d.y) < 0.21) {
		float disc = line(0.185 - length(d), a) * smoothstep(0.08, 0.20, w.r);
		vec2 g = vec2(d.x / 0.0625, d.y / 0.27 + 0.5);
		float tens = floor(number / 10.0 + 0.01);
		float two = step(0.5, tens);
		g.x += two;
		float cell = floor(g.x * 0.5 + 0.5);
		float dig = cell < 0.5 ? (two > 0.5 ? tens : number) : number - tens * 10.0;
		if (two < 0.5) { cell = 0.0; }
		float gx = (g.x - cell * 2.0) * 0.5 + 0.5;
		float sd = gx > 0.0 && gx < 1.0 && g.y > 0.0 && g.y < 1.0 && cell > -0.5 && cell < 1.5 ? texture(digit_tex, vec2((dig + 0.5 + (gx - 0.5) * 0.617) * 0.1, 1.0 - g.y)).r : 0.0;
		col = mix(col, number_color, disc);
		col = mix(col, vec3(0.012), smoothstep(0.44, 0.56, sd) * disc);
	}
	// ---- the sun has been at it
	float grey = dot(col, vec3(0.3, 0.55, 0.15));
	float chalk = fade * (0.25 + 0.75 * up) * (0.55 + 0.75 * w.b);
	col = mix(col, vec3(grey) * 1.10 + 0.02, chalk * 0.55);
	col *= 0.86 + 0.28 * w.b;
	// ---- chips, primer, rust
	float edge = 1.0 - body.g;
	edge = max(edge * edge * edge, vw * vw);
	float grain = w.b;
#ifdef FULL
	vec3 w2 = texture(wear_tex, q.yx * 2.3 + 0.31).rgb;
	grain = w2.b;
	float noise = w.r * 0.62 + w2.r * 0.38;
	float scr = max(w.g, w2.g * 0.8);
#else
	float noise = w.r * 0.8 + w.b * 0.2;
	float scr = w.g;
#endif
	float t = wear * (0.17 + 0.40 * edge + 0.27 * body.b) - noise;
	float bare = smoothstep(0.0, 0.03, t);
	float rust = smoothstep(0.025, 0.085, t);
	scr *= scratch * (0.45 + 0.55 * step(0.0, wear - 0.5));
	col = mix(col, primer, scr * 0.55);
	col = mix(col, primer * (0.8 + 0.4 * grain), bare);
	vec3 rc = mix(vec3(0.050, 0.018, 0.009), vec3(0.26, 0.085, 0.022), grain);
	col = mix(col, rc, rust);
	// rust washed down from the chips
	col = mix(col, col * vec3(0.86, 0.62, 0.44), smoothstep(-0.12, 0.0, t) * (1.0 - rust) * wear * 0.75);
	// ---- shut lines
	float shut = 1.0 - smoothstep(0.06, 0.06 + 0.10 + a * 12.0, body.r);
	shut *= min(1.0, 0.010 / a);
	float open = smoothstep(0.05, 0.55, ao_v) * (1.0 - 0.88 * shut);
	ALBEDO = col * mix(0.08, 1.0, open);
	float lac = gloss * (1.0 - chalk * 0.6) * (1.0 - bare) * (1.0 - 0.6 * scr);
	METALLIC = 0.0;
	ROUGHNESS = aa_rough(mix(0.78, 0.16, lac), n);
	SPECULAR = mix(0.25, 0.60, lac) * open;
	AO = ao_v;
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = vec3(0.0);
	vec2 dust = dirt_cover(lie, opos, 0.0);
	dust_k = dust.x;
	ALBEDO = mix(ALBEDO, dirt_col * dust.y * mix(0.3, 1.0, open), dust.x);
	ROUGHNESS = mix(ROUGHNESS, 0.95, min(1.0, dust.x * 1.5));
	SPECULAR *= 0.15 + 0.85 * (1.0 - dust.x);
	GROUND_REFLECTION(n, ao_v)
}

void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 e = LIGHT_COLOR * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {      // low sun behind: a thin bright edge, as on the car
		float back = max(-dot(VIEW, LIGHT), 0.0);
		float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		SPECULAR_LIGHT += e * back * back * rim * rim * rim * smoothstep(-0.3, 0.3, dot(NORMAL, LIGHT)) * mix(vec3(0.05), ALBEDO * 0.28 + 0.02, dust_k);
	}
	if (nl > 0.0) {
		vec3 h = normalize(VIEW + LIGHT);
		float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
		float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
		float r = max(ROUGHNESS, 0.09);
		float r4 = r * r * r * r;
		float b = (nh * r4 - nh) * nh + 1.0;
		DIFFUSE_LIGHT += e * nl / 3.14159;
		SPECULAR_LIGHT += e * nl * min(r4 / (3.14159 * b * b), 200.0) * 0.14 / max(lh * lh, 0.12) * (0.04 + 0.6 * pow(1.0 - lh, 5.0)) * SPECULAR_AMOUNT * 2.0;
	}
}
