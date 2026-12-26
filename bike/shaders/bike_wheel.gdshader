shader_type spatial;
// Tyre, rim, discs, sprocket and the motion-blurred spokes in one draw. UV.x = part (see wheel() in bike/src/make_bike.py), UV.y = radius
// on the discs. The tread is drawn from the position on the tyre, so it needs no texture.
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
uniform vec3 rim_color = vec3(0.020, 0.020, 0.022);
uniform vec3 stripe_color : source_color = vec3(0.8, 0.1, 0.05);
uniform float ring = 0.24;        // radius of the tyre's tube centre line
uniform float tube = 0.06;        // and of the tube itself
uniform float blur = 0.0;
uniform float disc_heat = 0.0;
varying vec3 opos;
varying float aux;
varying float ao_v;
varying flat float id;
void vertex() {
	opos = VERTEX;
	id = floor(UV.x);
	aux = UV.y;
	ao_v = COLOR.r;
}
float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
void fragment() {
	vec3 n = normalize(NORMAL);
	float px = max(length(dFdx(opos)), length(dFdy(opos)));
	float ao = ao_v;
	float rust = 0.6;
	EMISSION = vec3(0.0);
	SPECULAR = 0.5;
	if (id < 0.5) {
		float rad = length(opos.yz);
		float side = atan(abs(opos.x), rad - ring);                        // 0 on the crown, 1.57 on the shoulder
		float u = atan(opos.z, opos.y) * (ring + tube) ;
		float across = side * tube;
		float k = 6.2831853 * (ring + tube) / 24.0;                 // 24 repeats round the tyre
		float row = opos.x > 0.0 ? 0.5 : 0.0;
		float a = (fract(u / k + row - across * 9.0) - 0.5) * k;
		float gate = smoothstep(0.012, 0.016, across) * (1.0 - smoothstep(tube * 1.02, tube * 1.10, across));
		float b = (fract(u / k + row + 0.45 - across * 6.0) - 0.5) * k;
		float gate2 = smoothstep(tube * 0.62, tube * 0.68, across) * (1.0 - smoothstep(tube * 1.10, tube * 1.18, across));
		float e = max(px, 0.0004);
		float g = max((1.0 - smoothstep(0.0024 - e * 0.5, 0.0024 + e, abs(a))) * gate, (1.0 - smoothstep(0.0016 - e * 0.5, 0.0016 + e, abs(b))) * gate2);
		g *= (1.0 - blur) * (1.0 - smoothstep(0.003, 0.012, px));
		float wall = smoothstep(1.35, 1.50, side);
		float line = 1.0 - smoothstep(0.0006, 0.0006 + e, abs(rad - ring - 0.002));
		ALBEDO = mix(vec3(0.030, 0.0295, 0.029), vec3(0.018), wall);
		ALBEDO = mix(ALBEDO, vec3(0.003), g);
		ALBEDO += 0.03 * line * wall * (1.0 - blur * 0.5);
		ROUGHNESS = mix(0.82, 0.60, wall);
		ao *= 1.0 - 0.6 * g;
		METALLIC = 0.0;
		SPECULAR = 0.35;
		rust = 0.85;
	} else if (id < 2.5) {
		if (blur > 0.02 && length(opos.yz) < 0.196 && ign(FRAGCOORD.xy) < blur * 1.02) discard;
		ALBEDO = id < 1.5 ? rim_color : stripe_color;
		METALLIC = id < 1.5 ? 0.3 : 0.0;
		ROUGHNESS = aa_rough(0.28, n);
	} else if (id < 3.5) {
		float ang = atan(opos.z, opos.y) / 6.2831853;
		float r = aux;
		float row = floor(r / 0.015);
		vec2 q = vec2((fract(ang * 30.0 + row * 0.37) - 0.5) * r * 0.2094, (fract(r / 0.015) - 0.5) * 0.015);
		float e = max(px, 0.0003);
		float band = step(0.068, r) * (1.0 - step(0.154, r));
		float hole = band * (1.0 - smoothstep(0.0034 - e, 0.0034 + e, length(q))) * (1.0 - blur * 0.85) * (1.0 - smoothstep(0.003, 0.008, px));
		float carrier = 1.0 - smoothstep(0.106, 0.108, r);                // black alloy centre on the front discs
		if (tube < 0.075 && r < 0.104) {
			float arm = abs(fract(ang * 5.0 + 0.5 + r * 1.2) - 0.5) * r * 1.2566;
			if (arm > 0.011 + (0.104 - r) * 0.12 && r > 0.066 && ign(FRAGCOORD.xy + 7.0) >= blur * 0.85) discard;
		}
		float brushed = 0.92 + 0.08 * sin(r * 5200.0) * (1.0 - smoothstep(0.0002, 0.0008, px));
		ALBEDO = mix(vec3(0.36, 0.355, 0.35) * brushed, vec3(0.012), max(hole, tube < 0.075 ? carrier : 0.0));
		METALLIC = 0.9 * (1.0 - hole);
		ROUGHNESS = mix(0.34, 0.8, hole);
		EMISSION = vec3(1.0, 0.16, 0.02) * disc_heat * (1.0 - hole) * (1.0 - carrier);
		rust = 0.12;
	} else if (id < 4.5) {
		ALBEDO = vec3(0.16);
		METALLIC = 0.8;
		ROUGHNESS = 0.4;
	} else if (id < 5.5) {
		float r = length(opos.yz);
		float cover = mix(0.95, 0.62, smoothstep(0.05, 0.20, r));          // denser than the real spokes, so the dither reads as blur and not as holes
		if (ign(FRAGCOORD.xy) >= blur * cover * 1.05) discard;
		ALBEDO = rim_color * 1.2;
		METALLIC = 0.2;
		ROUGHNESS = 0.45;
		ao = 0.8;
	} else {
		ALBEDO = vec3(0.30, 0.29, 0.27);
		METALLIC = 0.9;
		ROUGHNESS = 0.45;
	}
	vec2 dust = dirt_cover(rust, opos * 1.6, blur * 0.8);
	ALBEDO = mix(ALBEDO, dirt_col * dust.y, dust.x);
	METALLIC *= 1.0 - dust.x;
	ROUGHNESS = mix(ROUGHNESS, 0.95, dust.x);
	SPECULAR *= 1.0 - 0.85 * dust.x;
	AO = ao;
	AO_LIGHT_AFFECT = 0.5;
	GROUND_REFLECTION(n, ao)
}
