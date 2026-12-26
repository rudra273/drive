// One material for every small part: the palette index in UV.x picks colour, roughness and metalness.
#include "res://car/shaders/ground.gdshaderinc"
#ifndef GRAIN
#include "res://car/shaders/dirt.gdshaderinc"
varying float lie;
#endif
uniform vec4 pal[16];     // rgb (linear), roughness
uniform float pal_m[16];
uniform float cabin = 8.0;
uniform vec3 cabin_light = vec3(0.10, 0.098, 0.095);   // through the glass: horizon and sun, not only what lands on the road
varying vec3 opos;
varying vec3 onrm;
varying flat vec4 pv;
varying flat vec2 pm;
varying float ao_v;

void vertex() {
	int i = clamp(int(UV.x), 0, 15);
	pv = pal[i];
	pm = vec2(pal_m[i], float(i));
	opos = VERTEX;
	onrm = NORMAL;
	ao_v = COLOR.r;
#ifndef GRAIN
	lie = dirt_lie(VERTEX, NORMAL);
#endif
}

void fragment() {
	vec3 col = pv.rgb;
	float r = pv.a;
#ifdef GRAIN
	// leather / suede grain and stitched feel, only up close in the cockpit
	float px = max(length(dFdx(opos)), length(dFdy(opos)));
	float soft = step(2.5, pm.y) * step(pm.y, 5.5);
	vec3 g = abs(fract(opos * 260.0) - 0.5);
	float grain = (g.x + g.y + g.z) * 0.667 * (1.0 - smoothstep(0.0008, 0.003, px)) * soft;
	if (pm.y > 12.5) {       // door cards and tunnel: satin carbon twill
		vec3 an = abs(onrm);
		vec2 p = (an.x > an.y && an.x > an.z ? opos.zy : (an.y > an.z ? opos.xz : opos.xy)) * 170.0;
		p = vec2(p.x + p.y, p.x - p.y) * 0.7071;
		float over = step(2.0, mod(floor(p.x) + floor(p.y), 4.0));
		col *= mix(1.0, over > 0.5 ? 1.25 : 0.75, 1.0 - smoothstep(0.001, 0.004, px));
	}
	col *= 1.0 - 0.35 * grain;
	r = min(1.0, r + 0.12 * grain);
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	col += pv.rgb * rim * 1.2 * soft;
#endif
	ALBEDO = col;
	ROUGHNESS = aa_rough(r, normalize(NORMAL));
	METALLIC = pm.x;
#ifndef GRAIN
	SPECULAR = 0.5 * smoothstep(0.05, 0.5, ao_v);
	vec2 dust = dirt_cover(lie, opos, 0.0);
	ALBEDO = mix(ALBEDO, dirt_col * dust.y, dust.x);
	ROUGHNESS = mix(ROUGHNESS, 0.95, min(1.0, dust.x * 1.5));
	METALLIC *= 1.0 - dust.x;
	SPECULAR *= 1.0 - 0.85 * dust.x;
#endif
	AO = ao_v * ao_v;
	AO_LIGHT_AFFECT = 0.4;
	EMISSION = vec3(0.0);
	GROUND_REFLECTION(normalize(NORMAL), ao_v)
#ifdef GRAIN
	EMISSION += col * cabin * cabin_light * mix(0.5, 1.0, ao_v) * (0.75 + 0.35 * onrm.y + 0.25 * onrm.z);   // light bouncing round the cabin
#endif
}
