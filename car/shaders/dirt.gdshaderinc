// Dust and mud on the bodywork. One amount (0 clean .. 1 filthy) spreads from the sills, the tail and behind the wheels.
// Costs nothing while clean, and one texture read per pixel once dirty.
uniform sampler2D dirt_tex : hint_default_black, filter_linear_mipmap, repeat_enable; // car/src/make_dirt.gd
uniform float dirt = 0.0;
uniform vec3 dirt_col : source_color = vec3(0.42, 0.33, 0.23);
uniform vec4 dirt_zone = vec4(0.20, 0.80, 0.7, 2.0);   // height where it is thickest and where it ends, z where the tail starts and ends
uniform vec2 dirt_axles = vec2(-1.4, 1.4);             // z of the first and last axle: spray lands behind them

// How readily dirt settles at a point of the body (object space). Vertex shader.
float dirt_lie(vec3 p, vec3 n) {
	float low = 1.0 - smoothstep(dirt_zone.x, dirt_zone.y, p.y);
	float tail = smoothstep(dirt_zone.z, dirt_zone.w, p.z) * (0.35 + 0.65 * max(n.z, 0.0));
	vec2 b = p.zz - dirt_axles;
	vec2 fan = smoothstep(vec2(0.15), vec2(0.45), b) * (1.0 - smoothstep(vec2(0.6), vec2(1.5), b)) * (1.0 - smoothstep(0.35, 0.95, p.y));
	return 0.13 + 0.62 * low + 0.55 * tail + 0.45 * max(fan.x, fan.y) + 0.16 * max(n.y, 0.0);
}

// x: how much of the surface is covered, y: grain. Fragment shader. soft hides the pattern (spinning wheels).
vec2 dirt_cover(float lie, vec3 p, float soft) {
	if (dirt < 0.004) return vec2(0.0, 1.0);
	// One skewed projection works for the flanks, the tail and the roof, with no seams.
	vec4 t = texture(dirt_tex, vec2(p.z + p.x * 0.7, p.y + p.x * 0.35) * 0.85);
	float n = mix(t.r, 0.5, soft);
	float g = mix(t.g, 0.5, soft);
	float k = lie * dirt * 1.5;
	float c = smoothstep(n * 0.6 - 0.12, n * 0.6 + 0.85, k) * (0.60 + 0.22 * g);
	return vec2(max(c, dirt * (0.10 + 0.22 * n)), 0.84 + 0.32 * g);   // a thin film everywhere, thick where it lies
}
