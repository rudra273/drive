shader_type spatial;
// The driver's cab and the saloon seen from inside. The eye has adapted to the cabin: BusVisual sets cabin_light accordingly.
uniform vec4 pal[16];      // rgb (linear), roughness
uniform float pal_m[16];
uniform float cabin = 8.0;
uniform vec3 cabin_light = vec3(0.10, 0.098, 0.095);
uniform vec3 ground_light = vec3(0.1);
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
	float px = max(length(dFdx(opos)), length(dFdy(opos)));
	float cloth = step(2.5, pm.y) * step(pm.y, 4.5);
	vec3 g = abs(fract(opos * 150.0) - 0.5);
	float grain = (g.x + g.y + g.z) * 0.667 * (1.0 - smoothstep(0.0012, 0.004, px)) * max(cloth, step(10.5, pm.y) * step(pm.y, 11.5) * 0.5);
	col *= 1.0 - 0.35 * grain;
	ALBEDO = col;
	ROUGHNESS = min(1.0, pv.a + 0.1 * grain);
	METALLIC = pm.x;
	SPECULAR = 0.35;
	AO = ao_v * ao_v;
	AO_LIGHT_AFFECT = 0.4;
	EMISSION = col * cabin * cabin_light * mix(0.45, 1.0, ao_v) * (0.75 + 0.35 * onrm.y + 0.25 * onrm.z);
}

// The shadow caster is a little smaller than the bus, so its edge would draw saw teeth on everything near the walls.
// The sun therefore reaches the inside as an even, soft light without shadows; lamps still count as usual.
void light() {
	float nl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT += LIGHT_COLOR * (0.30 * max(nl * 0.7 + 0.3, 0.0) / 3.14159);
	else DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (max(nl, 0.0) / 3.14159);
}
