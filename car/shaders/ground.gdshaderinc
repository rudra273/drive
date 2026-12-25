// The sky-only radiance map has no road in it. CarVisual feeds in the light coming back off the ground; reflections that
// point below the horizon see that instead of the sky (the crisp horizon line along the flanks of a real car),
// and downward-facing surfaces receive it as bounce light.
uniform vec3 ground_light = vec3(0.10, 0.098, 0.095);
#define GROUND_REFLECTION(nn, ao_term) { \
	vec3 wn = mat3(INV_VIEW_MATRIX) * (nn); \
	vec3 wr = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, nn); \
	float w0 = 0.03 + ROUGHNESS * 0.6; \
	float below = 1.0 - smoothstep(-w0, w0, wr.y + 0.01); \
	RADIANCE = vec4(ground_light * mix(1.0, 0.55, clamp(-wr.y * 1.6, 0.0, 1.0)), below); \
	EMISSION += ALBEDO * (1.0 - METALLIC) * ground_light * (0.5 - 0.5 * wn.y) * (ao_term); \
}

// widen the highlight where the surface turns within a pixel, so thin edges do not sparkle
float aa_rough(float r, vec3 n) { vec3 d = fwidth(n); return min(1.0, sqrt(r * r + min(dot(d, d) * 0.7, 0.36))); }
