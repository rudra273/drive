// horizontal rock layers in world height, the same on cliffs and on steep terrain
uniform vec3 strata_col[6];
uniform float strata_h = 4.6;
uniform vec3 tint_rock = vec3(1.0);
vec3 strata(vec3 w, float warp) {
	float h = w.y / strata_h + warp; float i = floor(h); float f = h - i;
	vec3 a = strata_col[int(hash12(vec2(i, 3.1)) * 5.99)]; vec3 b = strata_col[int(hash12(vec2(i + 1.0, 3.1)) * 5.99)];
	float thin = smoothstep(0.42, 0.5, f) * smoothstep(0.62, 0.54, f) * step(0.45, hash12(vec2(i, 8.7)));
	return mix(a, b, smoothstep(0.72, 1.0, f)) * (1.0 - 0.22 * thin);
}
