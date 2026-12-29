shader_type spatial;
// 18-inch slick with coloured lettering, spoked rim, centre nut and glowing brake drum in one draw. COLOR = (shade, part / 4).
#include "res://car/shaders/ground.gdshaderinc"
#include "res://car/shaders/dirt.gdshaderinc"
#include "res://formula/shaders/livery.gdshaderinc"
uniform vec3 band_color : source_color = vec3(0.85, 0.10, 0.08);
uniform vec3 rim_color : source_color = vec3(0.10, 0.105, 0.115);
uniform float blur = 0.0;
uniform float disc_heat = 0.0;

varying vec3 opos;
varying vec3 vc;
varying flat float pid;

void vertex() {
	opos = VERTEX;
	vc = COLOR.rgb;
	pid = floor(COLOR.g * 4.0 + 0.5);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float ao = mix(0.32, 1.0, vc.r);
	float r_rad = length(opos.yz);
	float px = length(vec2(dFdx(r_rad), dFdy(r_rad))) + 0.0015;
	EMISSION = vec3(0.0);
	METALLIC = 0.0;
	SPECULAR = 0.40;
	float take = 0.55;

	float ang = atan(opos.z, opos.y) / 6.2831853;
	if (pid < 0.5) {
		// slick: scrubbed, slightly shiny tread, matt wall with the lettering of tex_decals.png
		float tread = smoothstep(0.350, 0.357, r_rad);
		ALBEDO = mix(vec3(0.020, 0.020, 0.021), vec3(0.030, 0.029, 0.029), tread);
		float worn = scuff(fract(ang), opos.x, blur) * tread;
		ALBEDO += vec3(0.062, 0.060, 0.056) * worn;
		ROUGHNESS = mix(0.66, 0.52 + 0.12 * worn, tread);
		SPECULAR = 0.35;
		float v = (r_rad - 0.243) / 0.082;
		if (v > 0.0 && v < 1.0 && abs(opos.x) > 0.13) {
			float u = fract(-sign(opos.x) * ang * 2.0);
			float t = textureLod(decal_tex, vec2(u, 1.0 - 0.25 * v), clamp(log2(px * 1000.0), 0.0, 3.5)).r;
			// spinning: the lettering smears into two bright arcs with tails, which are seen going round
			float tail = fract(-sign(opos.x) * ang * 2.0);
			t = mix(smoothstep(0.3, 0.7, t), (0.21 + 0.375 * tail * tail * smoothstep(1.0, 0.92, tail)) * smoothstep(0.5, 0.25, abs(v - 0.5)), blur);
			ALBEDO = mix(ALBEDO, band_color * 0.85, t);
			ROUGHNESS = mix(ROUGHNESS, 0.5, t);
		}
		take = mix(0.5, 0.85, tread);
	} else if (pid < 1.5) {
		// forged rim and spokes
		ALBEDO = rim_color;
		METALLIC = 0.7;
		ROUGHNESS = aa_rough(0.30, n);
		float lip = 1.0 - smoothstep(0.0022, 0.0022 + px, abs(r_rad - 0.2255));
		ALBEDO = mix(ALBEDO, band_color * 0.8, lip * step(opos.x, -0.10) * 0.9);
		float inner = step(0.060, r_rad) * step(r_rad, 0.212);
		ALBEDO *= 1.0 + blur * inner * (0.9 * smoothstep(0.2, 1.0, sin(ang * 12.5663706)) - 0.35);   // a glint on two sides goes round with the spokes
	} else if (pid < 2.5) {
		ALBEDO = band_color * 0.8;
		METALLIC = 0.8;
		ROUGHNESS = aa_rough(0.28, n);
	} else {
		// carbon brake drum, glowing through its slots after hard braking
		ALBEDO = vec3(0.012, 0.012, 0.013) + vec3(0.018) * blur;
		METALLIC = 0.2;
		ROUGHNESS = 0.55;
		float hole = smoothstep(0.35, 0.45, abs(fract(ang * 30.0) - 0.5)) * smoothstep(0.120, 0.126, r_rad) * (1.0 - smoothstep(0.160, 0.166, r_rad));
		ALBEDO *= 1.0 - 0.7 * hole;
		EMISSION = vec3(1.0, 0.20, 0.025) * disc_heat * (hole * 1.6 + 0.10 * smoothstep(0.09, 0.14, r_rad));
		take = 0.15;
	}

	vec2 dust = dirt_cover(take, opos * 1.5, blur * 0.8);
	ALBEDO = mix(ALBEDO, dirt_col * dust.y * 0.85, dust.x * 0.85);
	METALLIC *= 1.0 - dust.x;
	ROUGHNESS = mix(ROUGHNESS, 0.95, dust.x);
	SPECULAR *= 1.0 - 0.85 * dust.x;
	AO = ao;
	AO_LIGHT_AFFECT = 0.55;
	GROUND_REFLECTION(n, ao)
}
