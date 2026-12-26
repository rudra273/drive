shader_type spatial;
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
// Tyre, steel rim, hub and the motion-blurred rim. Drawn as instances, so everything that depends on the wheel's own turn is
// worked out in the vertex shader. COLOR = (occlusion or blur coverage, part, tread flag).
uniform sampler2D tyre_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 rim_color = vec3(0.36, 0.365, 0.375);
uniform vec3 rim_polish = vec3(0.60, 0.61, 0.63);
uniform float blur = 0.0;
uniform float arch = 1.0;
varying vec3 opos;
varying vec3 vc;
varying flat float pid;
varying float up_shade;
varying vec3 tan_v;
varying vec3 bin_v;
void vertex() {
	opos = VERTEX;
	vc = COLOR.rgb;
	pid = floor(COLOR.g * 4.0 + 0.5);
	vec3 rel = (MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz;
	up_shade = mix(1.0, 0.42, arch * smoothstep(0.05, 0.46, rel.y));
	vec3 t = vec3(0.0, -VERTEX.z, VERTEX.y);
	vec3 r = vec3(0.0, VERTEX.y, VERTEX.z);
	tan_v = (MODELVIEW_MATRIX * vec4(t, 0.0)).xyz;
	bin_v = (MODELVIEW_MATRIX * vec4(COLOR.b > 0.5 ? vec3(1.0, 0.0, 0.0) : r, 0.0)).xyz;
}
float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
void fragment() {
	float ao = mix(0.25, 1.0, vc.r);
	EMISSION = vec3(0.0);
	METALLIC = 0.0;
	if (pid < 0.5) {
		vec3 t = texture(tyre_map, vec2(UV.x, 1.0 - UV.y)).rgb;
		vec2 xy = (t.xy * 2.0 - 1.0) * 1.1;
		xy.x *= 1.0 - blur;
		NORMAL = normalize(normalize(NORMAL) * sqrt(max(0.05, 1.0 - dot(xy, xy))) + normalize(tan_v) * xy.x + normalize(bin_v) * xy.y);
		float cav = mix(t.b, 0.72, blur * 0.6);
		if (vc.b > 0.5) {
			ALBEDO = mix(vec3(0.004), vec3(0.036, 0.0355, 0.035), cav);
			ROUGHNESS = 0.92;
			ao *= mix(0.35, 1.0, cav);
		} else {
			ALBEDO = vec3(0.024) * mix(0.9, 2.2, smoothstep(0.7, 0.95, t.b));
			ROUGHNESS = 0.74;
		}
		SPECULAR = 0.35;
	} else if (pid < 2.5) {
		if (blur > 0.02 && pid < 1.5 && ign(FRAGCOORD.xy) < blur * 1.02) discard;
		ALBEDO = pid < 1.5 ? rim_color : rim_polish;
		METALLIC = pid < 1.5 ? 0.55 : 0.9;
		ROUGHNESS = aa_rough(pid < 1.5 ? 0.42 : 0.24, normalize(NORMAL));
	} else {
		if (ign(FRAGCOORD.xy) >= blur * 1.02) discard;
		ALBEDO = mix(vec3(0.01), rim_color, vc.r * vc.r);
		METALLIC = 0.55 * vc.r;
		ROUGHNESS = 0.42;
		ao = mix(0.55, 1.0, vc.r);
	}
	vec2 dust = dirt_cover(pid < 0.5 ? 0.85 : 0.62, opos * 1.4, blur * 0.8);
	float k = dust.x * (pid < 0.5 ? 0.8 : 1.0);
	ALBEDO = mix(ALBEDO, dirt_col * dust.y * (pid < 0.5 ? 0.8 : 1.0), k);
	METALLIC *= 1.0 - dust.x;
	ROUGHNESS = mix(ROUGHNESS, 0.95, dust.x);
	SPECULAR *= 1.0 - 0.85 * dust.x;
	AO = ao * up_shade;
	AO_LIGHT_AFFECT = 0.6;
	GROUND_REFLECTION(normalize(NORMAL), ao * up_shade)
}
