shader_type spatial;
// Knobbly tyre, steel rim, brake drum and the smeared rim in one draw. COLOR = (occlusion or smear coverage, part / 4, aux).
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
uniform sampler2D wear_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 rim_color : source_color = vec3(0.55, 0.53, 0.50);
uniform vec3 lock_color : source_color = vec3(0.20, 0.20, 0.20);
uniform float wear = 0.6;
uniform float blur = 0.0;        // 0 parked .. 1 spinning fast
varying vec3 opos;
varying vec3 vc;
varying flat float pid;
varying float shade;
varying vec3 round_n;
void vertex() {
	opos = VERTEX;
	vc = COLOR.rgb;
	pid = floor(COLOR.g * 4.0 + 0.5);
	round_n = NORMAL;
	if (pid < 0.5 && COLOR.b > 0.4) {      // at speed knobs and grooves merge into one dark band, so they cannot strobe
		vec2 r = normalize(VERTEX.yz);
		float l = length(VERTEX.yz);
		VERTEX.yz = r * mix(l, 0.455, blur * 0.75 * step(l, 0.455));
		round_n = vec3(sign(VERTEX.x) * smoothstep(0.10, 0.17, abs(VERTEX.x)) * 0.7, r);
	}
	round_n = normalize((MODELVIEW_MATRIX * vec4(round_n, 0.0)).xyz);
	vec3 rel = (MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz;
	shade = mix(1.0, 0.55, smoothstep(0.10, 0.44, rel.y));
}
float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
void fragment() {
	float ao = mix(0.35, 1.0, vc.r);
	vec3 w = texture(wear_tex, vec2(opos.z + opos.x, opos.y) * 1.3).rgb;
	EMISSION = vec3(0.0);
	METALLIC = 0.0;
	SPECULAR = 0.35;
	float take = 0.62;
	if (pid < 0.5) {
		NORMAL = normalize(mix(normalize(NORMAL), normalize(round_n), blur * 0.85));
		float top = smoothstep(0.55, 0.95, vc.b);
		float worn = mix(top, 0.45, blur);
		ALBEDO = mix(vec3(0.030, 0.027, 0.024), vec3(0.080, 0.074, 0.067), worn) * (0.8 + 0.4 * w.b);
		ROUGHNESS = 0.88;
		SPECULAR = 0.28;
		ao = mix(ao, 0.85, blur * 0.7) * mix(vc.b > 0.4 && vc.b < 0.6 ? 0.55 : 1.0, 1.0, blur);
		take = 1.0 - 0.35 * top;
	} else if (pid < 2.5) {
		if (pid < 1.5 && blur > 0.02 && ign(FRAGCOORD.xy) < blur * 1.02) discard;
		vec3 c = pid < 1.5 ? rim_color : lock_color;
		float rust = smoothstep(0.0, 0.10, wear * 0.42 - w.r);
		ALBEDO = mix(c * (0.75 + 0.5 * w.b), mix(vec3(0.05, 0.018, 0.009), vec3(0.24, 0.08, 0.022), w.b), rust);
		METALLIC = 0.35 * (1.0 - rust);
		ROUGHNESS = aa_rough(mix(0.42, 0.85, rust), normalize(NORMAL));
	} else if (pid < 3.5) {
		ALBEDO = vec3(0.030, 0.027, 0.025);
		ROUGHNESS = 0.8;
		take = 0.35;
	} else {
		if (ign(FRAGCOORD.xy) >= blur * 1.02) discard;
		float cover = vc.r;
		ALBEDO = mix(vec3(0.02), rim_color * 0.9, cover * cover);
		METALLIC = 0.3 * cover;
		ROUGHNESS = 0.5;
		ao = mix(0.55, 1.0, cover);
	}
	vec2 dust = dirt_cover(take, opos * 1.4, blur * 0.8);
	dust.x = max(dust.x, 0.30 * (1.0 - smoothstep(0.6, 0.95, vc.b)) * step(pid, 0.5));      // sand never quite leaves the grooves
	ALBEDO = mix(ALBEDO, dirt_col * dust.y * (pid < 0.5 ? 0.75 : 1.0), dust.x * (pid < 0.5 ? 0.8 : 1.0));
	METALLIC *= 1.0 - dust.x;
	ROUGHNESS = mix(ROUGHNESS, 0.95, dust.x);
	SPECULAR *= 1.0 - 0.85 * dust.x;
	AO = ao * shade;
	AO_LIGHT_AFFECT = 0.6;
	GROUND_REFLECTION(normalize(NORMAL), ao * shade)
}
