uniform sampler2D wear_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 pal[16];      // rgb (linear), roughness
uniform float pal_m[16];
uniform float cabin = 8.0;
uniform vec3 cabin_light = vec3(0.10, 0.098, 0.095);   // CLOSE: the eye has adapted to the cabin
uniform vec3 ground_light = vec3(0.10, 0.098, 0.095);
uniform float wear = 0.6;
uniform float dash_lamp = 0.0;
varying flat vec4 pv;
varying flat vec2 pm;
varying float ao_v;
varying vec3 opos;
varying vec3 onrm;
void vertex() {
	int i = clamp(int(UV.x), 0, 15);
	pv = pal[i];
	pm = vec2(pal_m[i], float(i));
	ao_v = COLOR.r;
	opos = VERTEX;
	onrm = NORMAL;
}
void fragment() {
	vec3 col = pv.rgb;
	float r = pv.a;
	float ao = mix(0.35, 1.0, ao_v);
#ifdef CLOSE
	vec3 an = abs(onrm);
	vec3 w = texture(wear_tex, (an.y > max(an.x, an.z) ? opos.xz : an.x > an.z ? opos.zy : opos.xy) * 1.5).rgb;
	float px = max(length(dFdx(opos)), length(dFdy(opos)));
	bool metal = (pm.y > 4.5 && pm.y < 5.5) || (pm.y > 9.5 && pm.y < 11.5) || pm.y > 12.5 && pm.y < 13.5;
	bool cloth = pm.y > 2.5 && pm.y < 4.5;
	if (metal) {      // painted sheet and tube: scuffed, a little rust
		float t = wear * 0.33 - w.r * 0.8 - w.b * 0.2;
		col = mix(col * (0.80 + 0.4 * w.b), vec3(0.17, 0.16, 0.15), w.g * 0.6);
		col = mix(col, mix(vec3(0.040, 0.022, 0.014), vec3(0.125, 0.062, 0.034), w.b), smoothstep(0.0, 0.08, t));
		r = min(1.0, r + 0.2 * w.b);
	} else if (cloth) {
		vec3 g = abs(fract(opos * 170.0) - 0.5);
		col *= 1.0 - 0.4 * (g.x + g.y + g.z) * 0.667 * (1.0 - smoothstep(0.0010, 0.004, px));
	} else col *= 0.85 + 0.3 * w.b;
	vec3 lit = mix(vec3(dot(cabin_light, vec3(0.35, 0.45, 0.20))), cabin_light, 0.45);      // the eye takes most of the sunset's red out
	EMISSION = col * cabin * lit * mix(0.45, 1.0, ao_v) * (0.75 + 0.35 * onrm.y + 0.25 * onrm.z);
	EMISSION += col * vec3(1.0, 0.35, 0.10) * dash_lamp * 0.12 * ao;
	SPECULAR = 0.35;
#else
	EMISSION = col * ground_light * 1.5 * ao * (0.7 + 0.3 * onrm.y);
	SPECULAR = 0.2;
#endif
	ALBEDO = col;
	ROUGHNESS = r;
	METALLIC = pm.x;
	AO = ao_v * ao_v;
	AO_LIGHT_AFFECT = 0.4;
}
// The caster is a little smaller than the body, so its edge would draw saw teeth in here: the sun arrives soft and unshadowed.
void light() {
	float nl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT += LIGHT_COLOR * (0.30 * max(nl * 0.7 + 0.3, 0.0) / 3.14159);
	else DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (max(nl, 0.0) / 3.14159);
}
