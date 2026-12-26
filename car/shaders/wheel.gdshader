shader_type spatial;
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
// Tyre, rim, brake disc and the motion-blurred rim in one draw. COLOR = (ao or blur coverage, part id, aux).
uniform sampler2D tyre_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 rim_color = vec3(0.21, 0.214, 0.225);
uniform vec3 rim_polish = vec3(0.62, 0.63, 0.65);
uniform float blur = 0.0;        // 0 parked .. 1 spinning fast
uniform float disc_heat = 0.0;
uniform float arch = 1.0;        // darkens the part of the wheel tucked into the arch
varying vec3 opos;
varying vec3 vc;
varying flat float pid;
varying float up_shade;
void vertex() {
	opos = VERTEX;
	vc = COLOR.rgb;
	pid = floor(COLOR.g * 4.0 + 0.5);
	vec3 rel = (MODEL_MATRIX * vec4(VERTEX, 0.0)).xyz;
	up_shade = mix(1.0, 0.5, arch * smoothstep(0.08, 0.40, rel.y));
}
float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }
void fragment() {
	float ao = mix(0.3, 1.0, vc.r);
	EMISSION = vec3(0.0);
	if (pid < 0.5) {
		vec3 t = texture(tyre_map, vec2(UV.x, 1.0 - UV.y)).rgb;
		vec2 xy = (t.xy * 2.0 - 1.0) * 1.15;
		// the pattern smears out when the wheel spins
		xy.x *= 1.0 - blur;
		vec3 T = normalize(vec3(0.0, -opos.z, opos.y));
		vec3 R = normalize(vec3(0.0, opos.y, opos.z));
		vec3 B = vc.b > 0.5 ? vec3(1.0, 0.0, 0.0) : R;
		mat3 mv = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
		NORMAL = normalize(normalize(NORMAL) * sqrt(max(0.05, 1.0 - dot(xy, xy))) + mv * T * xy.x + mv * B * xy.y);
		float cav = mix(t.b, 0.72, blur * 0.6);
		if (vc.b > 0.5) {
			ALBEDO = mix(vec3(0.004), vec3(0.040, 0.039, 0.038), cav);
			ROUGHNESS = 0.9;
			ao *= mix(0.35, 1.0, cav);
		} else {
			ALBEDO = vec3(0.026, 0.0258, 0.026) * mix(0.8, 2.6, smoothstep(0.6, 0.95, t.b));
			ROUGHNESS = mix(0.72, 0.5, smoothstep(0.6, 0.95, t.b));
		}
		METALLIC = 0.0;
		SPECULAR = 0.35;
	} else if (pid < 2.5) {
		if (blur > 0.02 && ign(FRAGCOORD.xy) < blur * 1.02) discard;
		ALBEDO = pid < 1.5 ? rim_color : rim_polish;
		METALLIC = pid < 1.5 ? 0.85 : 1.0;
		ROUGHNESS = aa_rough(pid < 1.5 ? 0.3 : 0.2, normalize(NORMAL));
	} else if (pid < 3.5) {
		float r = UV.y;
		float ang = UV.x * 48.0;
		float row = floor((r - 0.105) / 0.021);
		vec2 q = vec2((fract(ang + row * 0.37) - 0.5) * r * 0.131, fract((r - 0.105) / 0.021) * 0.021 - 0.0105);
		float inb = step(0.0, row) * step(row, 3.0);
		float px = length(vec2(dFdx(r), dFdy(r))) + 0.0002;
		float hole = inb * (1.0 - smoothstep(0.0044 - px, 0.0044 + px, length(q))) * (1.0 - blur * 0.85);
		float brushed = 0.92 + 0.08 * sin(r * 5200.0) * (1.0 - smoothstep(0.0002, 0.0008, px));
		float hat = 1.0 - smoothstep(0.100, 0.103, r);
		ALBEDO = mix(vec3(0.34, 0.335, 0.33) * brushed, vec3(0.012), hole);
		ALBEDO = mix(ALBEDO, vec3(0.05), hat);
		METALLIC = 0.9 * (1.0 - hole);
		ROUGHNESS = mix(0.36, 0.8, hole);
		EMISSION = vec3(1.0, 0.16, 0.02) * disc_heat * (1.0 - hat) * (1.0 - hole);
	} else {
		if (ign(FRAGCOORD.xy) >= blur * 1.02) discard;
		float cover = vc.r;
		float r = UV.y;
		vec3 rimc = mix(rim_color, rim_polish * 0.6, vc.b / max(cover, 0.05));
		// what shows between the spokes: disc, then dark barrel
		vec3 behind = r < 0.2 ? vec3(0.13) : vec3(0.008);
		ALBEDO = mix(behind, rimc, cover * cover);
		METALLIC = 0.75 * cover;
		ROUGHNESS = 0.42;
		ao = mix(0.55, 1.0, cover);
	}
	// Tyres pick it up first, then the spokes; the disc wipes itself clean.
	vec2 dust = dirt_cover(pid < 0.5 ? 0.85 : pid > 2.5 && pid < 3.5 ? 0.12 : 0.62, opos * 1.6, blur * 0.8);
	ALBEDO = mix(ALBEDO, dirt_col * dust.y * (pid < 0.5 ? 0.8 : 1.0), dust.x * (pid < 0.5 ? 0.8 : 1.0));
	METALLIC *= 1.0 - dust.x;
	ROUGHNESS = mix(ROUGHNESS, 0.95, dust.x);
	SPECULAR *= 1.0 - 0.85 * dust.x;
	AO = ao * up_shade;
	AO_LIGHT_AFFECT = 0.6;
	GROUND_REFLECTION(normalize(NORMAL), ao * up_shade)
}
