shader_type spatial;
// The saloon as seen through the glass: palette colours, soft daylight, and the ceiling lamps after dark.
uniform vec4 pal[16];      // rgb (linear), roughness
uniform float pal_m[16];
uniform vec3 ground_light = vec3(0.10, 0.098, 0.095);
uniform float cabin_lamp = 0.0;
varying flat vec4 pv;
varying flat float idx;
varying float ao_v;
varying float up;
varying float high;
void vertex() {
	int i = clamp(int(UV.x), 0, 15);
	pv = pal[i];
	idx = float(i);
	ao_v = COLOR.r;
	up = NORMAL.y;
	high = clamp((VERTEX.y - 1.0) / 1.6, 0.0, 1.0);
}
void fragment() {
	ALBEDO = pv.rgb;
	ROUGHNESS = pv.a;
	METALLIC = 0.0;
	SPECULAR = 0.2;
	AO = ao_v * ao_v;
	AO_LIGHT_AFFECT = 0.5;
	float ao = mix(0.35, 1.0, ao_v);
	EMISSION = pv.rgb * ground_light * 1.6 * ao * (0.7 + 0.3 * up);
	EMISSION += pv.rgb * vec3(1.0, 0.80, 0.56) * cabin_lamp * ao * (0.35 + 0.25 * high + 0.40 * max(up, 0.0));
	if (idx > 11.5 && idx < 12.5) EMISSION += vec3(1.0, 0.82, 0.60) * cabin_lamp * 1.3;
}

// The shadow caster is a little smaller than the bus, so its edge would draw saw teeth on everything near the walls.
// The sun therefore reaches the inside as an even, soft light without shadows; lamps still count as usual.
void light() {
	float nl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT += LIGHT_COLOR * (0.30 * max(nl * 0.7 + 0.3, 0.0) / 3.14159);
	else DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (max(nl, 0.0) / 3.14159);
}
