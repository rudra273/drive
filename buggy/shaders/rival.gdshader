shader_type spatial;
// A whole rival in one draw: body, trim, lamps, four wheels and the flag. COLOR.g = part / 8, COLOR.b = wheel / 8, lamp kind / 10 or strip.
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
#include "flag.gdshaderinc"
uniform sampler2D body_tex : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D wear_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D digit_tex : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec4 pal[16];
uniform float pal_m[16];
uniform vec3 base_color : source_color = vec3(0.6, 0.1, 0.05);
uniform vec3 second_color : source_color = vec3(0.8, 0.75, 0.6);
uniform vec3 flag_color : source_color = vec3(0.72, 0.03, 0.02);
uniform float number = 7.0;
uniform float wear = 0.6;
uniform vec4 hub_y = vec4(0.46);      // hub heights FL FR RL RR
uniform vec4 hub_x = vec4(0.92, 0.96, -1.40, 1.40);   // half tracks front and rear, z of the axles
uniform vec2 roll = vec2(0.0);        // steering angle (+ right), wheel spin
uniform float blur = 0.0;
uniform float head = 0.0;
uniform float brake = 0.0;
varying vec3 opos;
varying flat vec4 pv;
varying flat vec3 k;                  // part, metalness, aux
varying float ao_v;
varying float lie;
varying vec3 onrm;
varying vec2 wheel_p;                 // wheel: position on the disc, before it turns
void vertex() {
	float part = floor(COLOR.g * 8.0 + 0.5);
	ao_v = COLOR.r;
	k = vec3(part, 0.0, COLOR.b);
	pv = vec4(0.0);
	lie = 0.8;
	wheel_p = VERTEX.yz;
	if (part < 2.5 || part > 6.5) {
		lie = dirt_lie(VERTEX, NORMAL);
		if (part > 0.5 && part < 1.5) { int i = clamp(int(UV.x), 0, 15); pv = pal[i]; k.y = pal_m[i]; }
	} else if (part > 3.5 && part < 4.5) {
		int w = int(COLOR.b * 8.0 + 0.5);
		bool front = w < 2;
		bool right = (w & 1) == 1;
		float a = -roll.y;
		mat3 m = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(a), sin(a)), vec3(0.0, -sin(a), cos(a)));
		if (front) { float s = -roll.x; m = mat3(vec3(cos(s), 0.0, -sin(s)), vec3(0.0, 1.0, 0.0), vec3(sin(s), 0.0, cos(s))) * m; }
		float side = right ? 1.0 : -1.0;
		if (UV.x < 0.1 && UV.y > 0.4) VERTEX.yz *= mix(1.0, 0.455 / max(length(VERTEX.yz), 0.455), blur * 0.6);
		VERTEX = m * VERTEX + vec3(side * (front ? hub_x.x : hub_x.y), hub_y[w], front ? hub_x.z : hub_x.w);
		NORMAL = m * NORMAL;
		k.y = UV.x;
		k.z = UV.y;
	} else flag_vertex(VERTEX, NORMAL, part < 3.5 ? 1.0 : 0.0, UV.x, COLOR.b);
	opos = VERTEX;
	onrm = NORMAL;
}
void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 an = abs(onrm);
	vec2 q = an.y > max(an.x, an.z) ? vec2(opos.z, opos.x + 0.4) : an.z > an.x ? vec2(opos.x + 0.3, opos.y) : vec2(opos.z + sign(opos.x) * 0.37, opos.y);
	vec3 w = texture(wear_tex, q * 0.55).rgb;
	vec3 col = pv.rgb;
	float r = pv.a;
	float spec = 0.4;
	float dusty = 1.0;
	EMISSION = vec3(0.0);
	METALLIC = 0.0;
	vec3 rc = mix(vec3(0.050, 0.018, 0.009), vec3(0.26, 0.085, 0.022), w.b);
	if (k.x < 0.5) {
		vec3 body = texture(body_tex, vec2(UV.x, 1.0 - UV.y)).rgb;
		float ax = abs(opos.x);
		float a = length(fwidth(opos)) + 0.001;
		col = mix(base_color, second_color, smoothstep(-a, a, 0.235 - ax) * smoothstep(-a, a, ax - 0.055) * step(0.95, opos.y));
		vec2 d = vec2(opos.z * -sign(opos.x), opos.y - 0.80);
		if (ax > 0.70 && length(d) < 0.21) {
			col = mix(col, vec3(0.62, 0.58, 0.48), smoothstep(-a, a, 0.185 - length(d)));
			float tens = floor(number / 10.0 + 0.01);
			float two = step(0.5, tens);
			float x = d.x / 0.125 + 0.5 + 0.5 * two;
			float cell = two * step(1.0, x);
			float dig = two > 0.5 && cell < 0.5 ? tens : number - tens * 10.0;
			float gx = x - cell;
			if (gx > 0.0 && gx < 1.0) col = mix(col, vec3(0.012), smoothstep(0.42, 0.58, texture(digit_tex, vec2((dig + 0.5 + (gx - 0.5) * 0.617) * 0.1, 0.5 - d.y / 0.27)).r));
		}
		col = mix(col, vec3(dot(col, vec3(0.3, 0.55, 0.15))) * 1.10 + 0.02, 0.30 * w.b) * (0.86 + 0.28 * w.b);
		float edge = max(pow(1.0 - body.g, 3.0), k.z * k.z);
		col = mix(col, rc, smoothstep(0.0, 0.06, wear * (0.17 + 0.40 * edge + 0.27 * body.b) - w.r * 0.8 - w.b * 0.2));
		float open = smoothstep(0.05, 0.55, ao_v) * (1.0 - 0.85 * (1.0 - smoothstep(0.06, 0.16 + a * 12.0, body.r)) * min(1.0, 0.010 / a));
		col *= mix(0.08, 1.0, open);
		r = 0.55;
		spec = 0.45 * open;
	} else if (k.x < 1.5) {
		METALLIC = k.y;
		r = min(1.0, r + 0.15 * w.b);
	} else if (k.x < 2.5) {
		float kind = floor(k.z * 10.0 + 0.5);
		dusty = 0.5;
		r = 0.15;
		if (kind > 0.5 && kind < 1.5) { col = vec3(0.36, 0.009, 0.007); dusty = 0.2; EMISSION = vec3(1.0, 0.018, 0.006) * (0.05 + head * 0.7 + brake * 1.3); }
		else { float b = smoothstep(1.0, 0.2, length(UV * 2.0 - 1.0)); col = mix(vec3(0.10), vec3(0.42), b); EMISSION = kind < 0.5 ? vec3(1.0, 0.86, 0.62) * head * (0.8 + 4.0 * b) : vec3(0.0); }
	} else if (k.x < 3.5) {
		col = cloth_color(UV.x, UV.y, flag_color, w.b);
		r = 1.0; spec = 0.0; dusty = 0.15;
		EMISSION = col * ground_light * 0.6;
	} else if (k.x < 4.5) {
		if (k.y < 0.1) { col = mix(vec3(0.040, 0.034, 0.028), vec3(0.085, 0.078, 0.070), smoothstep(0.5, 1.0, k.z)); r = 0.9; spec = 0.25; dusty = 0.7; }
		else if (k.y > 0.6) { col = vec3(0.02); r = 0.9; }
		else { col = k.y < 0.4 ? vec3(0.22, 0.21, 0.19) : vec3(0.05); col = mix(col, rc, smoothstep(0.0, 0.1, wear * 0.4 - w.r)); r = 0.5; METALLIC = 0.2; }
		if (k.y > 0.2 && k.y < 0.4) {      // eight spokes, painted on
			float d = length(wheel_p);
			float gap = smoothstep(0.42, 0.52, abs(fract(atan(wheel_p.y, wheel_p.x) * 1.27324) - 0.5) * 2.0);
			col *= mix(1.0, 0.07, (1.0 - mix(gap, 0.5, blur)) * smoothstep(0.075, 0.085, d) * (1.0 - smoothstep(0.180, 0.190, d)));
			col *= mix(1.0, 0.6, blur);
		}
	} else if (k.x < 6.5) { col = vec3(0.05); r = 0.7; }
	else { col = vec3(0.004, 0.005, 0.006); r = 0.06; spec = 0.8; dusty = 0.45; }
	vec2 dust = dirt_cover(lie, opos, 0.0) * vec2(dusty, 1.0);
	ALBEDO = mix(col, dirt_col * dust.y * mix(0.4, 1.0, ao_v), dust.x);
	ROUGHNESS = aa_rough(mix(r, 0.95, min(1.0, dust.x * 1.5)), n);
	METALLIC *= 1.0 - dust.x;
	SPECULAR = spec * (1.0 - 0.85 * dust.x);
	AO = ao_v;
	AO_LIGHT_AFFECT = 0.45;
	GROUND_REFLECTION(n, ao_v)
}
void light() {
	float nl = dot(NORMAL, LIGHT);
	vec3 e = LIGHT_COLOR * ATTENUATION;
	if (!LIGHT_IS_DIRECTIONAL) e /= 1.0 + 0.45 * max(e.r, max(e.g, e.b));      // the player's headlamps a few metres behind must not bleach the colour
	float into = max(-dot(VIEW, LIGHT), 0.0);
	if (k.x > 2.5 && k.x < 3.5) {
		DIFFUSE_LIGHT += e / 3.14159 * (max(nl * 0.8 + 0.2, 0.0) + vec3(1.35, 0.85, 0.7) * max(-nl * 0.7 + 0.3, 0.0) * (0.55 + 1.5 * into * into * into));
	} else {
		nl = max(nl, 0.0);
		vec3 h = normalize(VIEW + LIGHT);
		float nh = max(dot(NORMAL, h), 0.0);
		float rr = max(ROUGHNESS, 0.1);
		float r4 = rr * rr * rr * rr;
		float b = (nh * r4 - nh) * nh + 1.0;
		DIFFUSE_LIGHT += e * nl / 3.14159;
		SPECULAR_LIGHT += e * nl * min(r4 / (3.14159 * b * b), 100.0) * 0.4 * mix(vec3(0.04), ALBEDO, METALLIC) * SPECULAR_AMOUNT * 2.0;
		if (LIGHT_IS_DIRECTIONAL) { float rim = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0); SPECULAR_LIGHT += e * into * into * rim * rim * rim * smoothstep(-0.3, 0.3, dot(NORMAL, LIGHT)) * 0.10; }
	}
}
