shader_type spatial;
// Complete single-draw Formula GP rival: painted monocoque/wings, carbon floor/halo/wishbones,
// FIA rear flashing rain/brake LED, driver helmet, and four vertex-steered/spinning exposed slick wheels!
// COLOR.g = part / 8: 0 paint, 1 accent paint, 2 carbon/trim, 3 rear rain/head lamp, 4 wheel (COLOR.b = wheel index / 8), 5 wing ends, 6 dark, 7 visor.
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
#include "res://formula/shaders/livery.gdshaderinc"
uniform vec3 base_color : source_color = vec3(0.65, 0.04, 0.04);
uniform vec3 second_color : source_color = vec3(0.92, 0.92, 0.90);
uniform vec3 band_color : source_color = vec3(0.88, 0.12, 0.10);
uniform vec4 hub_y = vec4(0.36);
uniform vec4 hub_x = vec4(0.83, 0.81, -1.70, 1.70); // front half-track, rear half-track, front axle z, rear axle z
uniform vec2 roll = vec2(0.0);                      // steer (+ right), spin
uniform float blur = 0.0;
uniform float head = 0.0;
uniform float brake = 0.0;
uniform float pulse = 0.0;

varying vec3 opos;
varying vec3 onrm;
varying flat vec3 k; // part, wheel_r_or_aux, aux2
varying float ao_v;
varying float lie;
varying vec3 wheel_local;

void vertex() {
	float part = floor(COLOR.g * 8.0 + 0.5);
	ao_v = COLOR.r;
	k = vec3(part, UV.x, COLOR.b);
	lie = 0.75;
	wheel_local = VERTEX;
	if (part > 3.5 && part < 4.5) {
		int w = int(COLOR.b * 8.0 + 0.5);
		bool front = w < 2;
		bool right = (w & 1) == 1;
		float a = -roll.y;
		mat3 m = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(a), sin(a)), vec3(0.0, -sin(a), cos(a)));
		if (front) {
			float s = -roll.x;
			m = mat3(vec3(cos(s), 0.0, -sin(s)), vec3(0.0, 1.0, 0.0), vec3(sin(s), 0.0, cos(s))) * m;
		}
		float side = right ? 1.0 : -1.0;
		vec3 v_scaled = VERTEX * vec3(front ? 1.0 : 1.18, 1.0, 1.0);
		VERTEX = m * v_scaled + vec3(side * (front ? hub_x.x : hub_x.y), hub_y[w], front ? hub_x.z : hub_x.w);
		NORMAL = normalize(m * NORMAL);
	} else {
		lie = dirt_lie(VERTEX, NORMAL);
	}
	opos = VERTEX;
	onrm = NORMAL;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float px = max(length(dFdx(opos)), length(dFdy(opos))) + 0.001;
	vec3 col = vec3(0.04);
	float r = 0.45;
	float spec = 0.5;
	float dusty = 1.0;
	METALLIC = 0.0;
	EMISSION = vec3(0.0);

	if (k.x < 1.5 || (k.x > 4.5 && k.x < 5.5)) {
		vec4 look = livery(opos, normalize(onrm), k.x < 0.5 ? 0.0 : k.x < 1.5 ? 2.0 : 1.0, base_color, second_color, px);
		col = mix(look.rgb, vec3(0.022, 0.023, 0.026), look.a);
		METALLIC = 0.25 * (1.0 - look.a);
		r = mix(0.16, 0.30, look.a);
		spec = 0.75;
	} else if (k.x < 2.5) {
		// Carbon fibre floor, wings, halo, wishbones & helmet accent
		col = k.y > 0.5 ? second_color * 0.85 : vec3(0.035, 0.036, 0.039);
		METALLIC = 0.28;
		r = 0.28;
		spec = 0.55;
	} else if (k.x < 3.5) {
		// FIA central rear rain/ERS blinking LED & front nose night LEDs
		dusty = 0.2;
		r = 0.12;
		if (opos.z > 0.0) {
			col = vec3(0.28, 0.008, 0.006);
			EMISSION = vec3(1.0, 0.025, 0.008) * (0.25 + pulse * 1.1 + head * 0.6 + brake * 1.8);
		} else {
			col = vec3(0.18, 0.20, 0.24);
			EMISSION = vec3(0.90, 0.95, 1.0) * head * 3.2;
		}
	} else if (k.x < 4.5) {
		// Slick wheel + compound sidewall ring + dark aero rim
		float wr = length(wheel_local.yz);
		float ang = atan(wheel_local.z, wheel_local.y) / 6.2831853;
		if (wr < 0.231) {
			float spoke = smoothstep(0.30, 0.42, abs(fract(ang * 10.0) - 0.5) + 0.10 * smoothstep(0.05, 0.22, wr));
			col = mix(vec3(0.17, 0.175, 0.185), vec3(0.008), mix(spoke, mix(spoke, 0.55, 0.45), blur) * step(0.055, wr) * step(wr, 0.212));
			col = wr < 0.026 ? band_color : col;
			r = 0.32;
			METALLIC = 0.6;
		} else {
			col = vec3(0.021, 0.021, 0.022);
			col += vec3(0.062, 0.060, 0.056) * scuff(fract(ang), wheel_local.x, blur) * smoothstep(0.345, 0.355, wr);
			r = 0.62;
			float v = (wr - 0.243) / 0.082;
			if (v > 0.0 && v < 1.0 && abs(wheel_local.x) > 0.13) {
				float u = fract(-sign(wheel_local.x) * ang * 2.0);
				float t = textureLod(decal_tex, vec2(u, 1.0 - 0.25 * v), clamp(log2(px * 1000.0), 0.0, 3.5)).r;
				col = mix(col, band_color * 0.85, mix(t, (0.21 + 0.375 * u * u * smoothstep(1.0, 0.92, u)) * smoothstep(0.5, 0.25, abs(v - 0.5)), blur));
			}
		}
		dusty = 0.75;
	} else if (k.x < 6.5) {
		col = vec3(0.006);
		r = 0.8;
		spec = 0.1;
	} else {
		// Reflective dark helmet visor
		col = vec3(0.01, 0.012, 0.016);
		r = 0.06;
		METALLIC = 0.65;
		spec = 0.95;
		dusty = 0.35;
	}

	float open = smoothstep(0.05, 0.58, ao_v);
	col *= mix(0.18, 1.0, open);
	vec2 dust = dirt_cover(lie, opos, 0.0) * vec2(dusty, 1.0);
	ALBEDO = mix(col, dirt_col * dust.y * mix(0.4, 1.0, ao_v), dust.x);
	ROUGHNESS = aa_rough(mix(r, 0.95, min(1.0, dust.x * 1.5)), n);
	METALLIC *= 1.0 - dust.x;
	SPECULAR = spec * (1.0 - 0.85 * dust.x);
	AO = ao_v;
	AO_LIGHT_AFFECT = 0.42;
	GROUND_REFLECTION(n, ao_v)
}
