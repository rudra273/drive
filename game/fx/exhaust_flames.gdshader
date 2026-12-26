shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Nitro flames, one draw for every pipe. VERTEX: pipe mouth, NORMAL: where it blows, UV: corner.
// COLOR.r: phase, COLOR.g: 0 flame, 0.5 halo, 1 light on the road (a real quad, not a sprite).
uniform float power = 0.0;  // 0 out .. 1 burning, above 1 for the flash as it lights
uniform float reach = 0.95; // m
uniform float halo = 0.5;   // Low has no glow pass, so its painted halo is stronger
varying vec2 p;             // metres along and across the flame
varying flat vec4 f;        // projected length, radius, phase, kind

void vertex() {
	float ph = COLOR.r * 40.0;
	float flick = 0.86 + 0.09 * sin(TIME * 71.0 + ph) + 0.07 * sin(TIME * 113.0 + ph * 2.3);
	f = vec4(0.0, 1.0, ph, COLOR.g);
	p = UV * 2.0 - 1.0;
	if (COLOR.g > 0.75) {
		f.y = flick;
		vec4 c = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		POSITION = PROJECTION_MATRIX * vec4(c.xyz * 0.95, 1.0);
	} else {
		bool wide = COLOR.g > 0.25;
		float len = reach * power * flick;
		vec3 a = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 axis = mat3(MODELVIEW_MATRIX) * NORMAL;
		if (wide) { a += axis * len * 0.35; len *= 0.3; }
		vec3 b = a + axis * len;
		a.z = min(a.z, -0.05);
		// Both ends in the plane of the mouth, so the sprite is right from the side and from straight behind.
		vec2 d = b.xy * (a.z / min(b.z, -0.05)) - a.xy;
		float l = length(d);
		vec2 along = l > 0.0005 ? d / l : vec2(0.0, 1.0);
		float r = (wide ? 0.42 : 0.105) * min(0.55 + 0.45 * power, 1.25) * mix(1.0, flick, 0.5);
		p = vec2(p.x * (l * 0.5 + r) + l * 0.5, p.y * r);
		f.x = l;
		f.y = r;
		POSITION = PROJECTION_MATRIX * vec4(a.xy + along * p.x + vec2(-along.y, along.x) * p.y, a.z, 1.0);
		// Depth of its nearer end: the bumper must not cut through it.
		vec4 n = PROJECTION_MATRIX * vec4(0.0, 0.0, min(max(a.z, b.z) + 0.05, -0.06), 1.0);
		POSITION.z = n.z / n.w * POSITION.w;
	}
	if (power < 0.01) POSITION = vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	float on = min(power, 1.4);
	if (f.w > 0.75) {
		float q = max(1.0 - dot(p, p), 0.0);
		ALBEDO = vec3(0.50, 0.30, 0.28) * q * q * 0.42 * on * f.y;
	} else {
		float t = clamp(p.x / max(f.x, 0.02), 0.0, 1.0);
		float d = length(vec2(p.x - clamp(p.x, 0.0, f.x), p.y)) / f.y;
		if (f.w > 0.25) {
			float q = max(1.0 - d, 0.0);
			ALBEDO = mix(vec3(0.34, 0.42, 1.0), vec3(1.0, 0.45, 0.16), 0.55) * q * q * q * halo * on;
		} else {
			float w = mix(0.95, 0.30, t) * (0.90 + 0.10 * sin(p.x * 34.0 - TIME * 60.0 + f.z));
			float body = max(1.0 - d / w, 0.0);
			float core = max(1.0 - d / (w * 0.55), 0.0) * (1.0 - t * 0.75) * (0.82 + 0.18 * sin(p.x * 48.0 - TIME * 25.0));
			vec3 tint = mix(vec3(0.16, 0.34, 1.0), vec3(1.0, 0.40, 0.08), smoothstep(0.10, 0.65, t));
			ALBEDO = (tint * body * (0.5 + body) * 1.7 + vec3(1.0, 0.94, 0.86) * core * 2.6) * on;
		}
	}
}
