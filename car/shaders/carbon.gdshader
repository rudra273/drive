shader_type spatial;
// Satin-lacquered 2x2 twill carbon for sills, bumper, roof and mirrors. Weave is procedural and fades to its average.
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
uniform vec3 tint = vec3(0.050, 0.051, 0.054);
varying vec3 opos;
varying vec3 onrm;
varying float ao_v;
varying float lie;
void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
	ao_v = COLOR.r;
	lie = dirt_lie(VERTEX, NORMAL);
}
void fragment() {
	vec3 a = abs(onrm);
	vec2 p = a.x > a.y && a.x > a.z ? opos.zy : (a.y > a.z ? opos.xz : opos.xy);
	float px = max(length(dFdx(p)), length(dFdy(p)));
	p = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * p * 120.0;
	vec2 c = floor(p);
	vec2 f = fract(p) - 0.5;
	float over = step(2.0, mod(c.x + c.y, 4.0));                  // warp over weft, 2x2 twill
	float across = over > 0.5 ? f.x : f.y;
	float w = 1.0 - smoothstep(0.0012, 0.0055, px);
	float thread = (over > 0.5 ? 1.35 : 0.65) * (1.0 - 1.6 * across * across);
	ALBEDO = tint * mix(0.95, thread, w);
	float open = smoothstep(0.05, 0.6, ao_v);
	ALBEDO *= mix(0.2, 1.0, open);
	SPECULAR = 0.5 * open;
	METALLIC = 0.3 * open;
	ROUGHNESS = aa_rough(0.24, normalize(NORMAL));
	vec2 dust = dirt_cover(lie, opos, 0.0);
	ALBEDO = mix(ALBEDO, dirt_col * dust.y * mix(0.3, 1.0, open), dust.x);
	ROUGHNESS = mix(ROUGHNESS, 0.95, min(1.0, dust.x * 1.5));
	METALLIC *= 1.0 - dust.x;
	SPECULAR *= 1.0 - 0.85 * dust.x;
	AO = ao_v;
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = vec3(0.0);
	GROUND_REFLECTION(normalize(NORMAL), ao_v)
}
