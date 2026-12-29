shader_type spatial;
// Cars, vans, trucks, buses and bikes on the road, lit like the street furniture of the city. For the kinds in UV2.x see worlds/build/traffic.py.
// INSTANCE_CUSTOM: wheel angle, steering angle, lights (1 brake, 2 left, 4 right) + 8 * model, paint.
#include "res://worlds/kit_city/shaders/kit.gdshaderinc"
uniform vec3 paints[12];
uniform bool far = false;      // the mesh of all models at once: show only this one's
varying flat float v_k;
varying flat float v_g;
varying vec3 v_w;
varying vec3 v_c;
void vertex() {
	float k = floor(UV2.x + 0.5);
	float bits = mod(floor(INSTANCE_CUSTOM.z + 0.5), 8.0);
	v_k = k; v_g = 0.0; v_c = COLOR.rgb;
	if (k > 7.5 && k < 8.5) v_c *= paints[int(INSTANCE_CUSTOM.w + 0.5)];
	if (far && floor(UV.x + 0.5) != floor(INSTANCE_CUSTOM.z / 8.0 + 0.01)) VERTEX = vec3(0.0);
	if (k > 8.5 && k < 9.5) {      // rolls about its hub, and the front ones steer
		vec3 p = VERTEX - vec3(0.0, UV.x, UV.y);
		float a = -INSTANCE_CUSTOM.x, s = -INSTANCE_CUSTOM.y * UV2.y, side = sign(VERTEX.x) * abs(p.x);
		mat3 r = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(a), sin(a)), vec3(0.0, -sin(a), cos(a)));
		p = r * p; NORMAL = r * NORMAL;
		mat3 t = mat3(vec3(cos(s), 0.0, -sin(s)), vec3(0.0, 1.0, 0.0), vec3(sin(s), 0.0, cos(s)));
		vec3 hub = vec3(side - sign(side) * min(abs(side), 0.12), 0.0, 0.0);
		p = hub + t * (p - hub); NORMAL = t * NORMAL;
		VERTEX = p + vec3(0.0, UV.x, UV.y);
	}
	else if (k > 9.5 && k < 10.5) v_g = mod(bits, 2.0) > 0.5 ? 1.5 : 0.55 * lamps;
	else if (k > 10.5 && k < 11.5) v_g = 0.10 + 2.2 * lamps;
	else if (k > 11.5) {
		bool on = UV2.y < 0.0 ? mod(floor(bits / 2.0), 2.0) > 0.5 : bits > 3.5;
		v_g = on ? step(0.5, fract(TIME * 1.5)) * 1.9 : 0.0;
	}
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 a = v_c, e = vec3(0.0);
	if (v_k > 6.5 && v_k < 8.5) {
		bool paint = v_k > 7.5;
		vec3 vd = normalize(v_w - CAMERA_POSITION_WORLD), n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), r = reflect(vd, n);
		float f = pow(1.0 - clamp(-dot(vd, n), 0.0, 1.0), 4.0) * (paint ? 0.30 : 0.55) + (paint ? 0.035 : 0.16);
		e = mix(vec3(dot(sky_hor, vec3(0.12))), mix(sky_hor * 0.55, sky_top, smoothstep(0.15, 0.75, r.y)), smoothstep(-0.12, 0.10, r.y)) * f;
		e += lamps * lamp_col * f * 0.9 * smoothstep(0.02, 0.22, r.y) * (1.0 - smoothstep(0.30, 0.70, r.y));
	}
	else e = a * v_g;
	e += a * lamps * (night_amb * 3.0 + lamp_col * 0.30);
	ALBEDO = a; EMISSION = e; ROUGHNESS = 0.6; SPECULAR = 0.3; FOG = kit_fog(v_w, CAMERA_POSITION_WORLD);
}
void light() {
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0), 40.0) * 0.25 * ATTENUATION * LIGHT_COLOR / PI;
}
