// The sky-only radiance map has no road in it. CarVisual feeds in the light coming back off the ground; reflections that
// point below the horizon see that instead of the sky (the crisp horizon line along the flanks of a real car),
// and downward-facing surfaces receive it as bounce light.
uniform vec3 ground_light = vec3(0.10, 0.098, 0.095);
// What stands beside the road, set by the world (worlds/open_world.gd, info.reflect): a repeating strip on two upright walls left and right of the
// vehicle. It slides along the body with the distance driven. One texture read, none where strength is 0.
global uniform sampler2D refl_strip : source_color, filter_linear_mipmap, repeat_enable;
global uniform vec4 refl_env; // strength, metres driven, distance of the walls, their height (the strip is 4 times as long)
#ifndef REFL_SOFT
#define REFL_SOFT 0.0
#endif
vec4 beside(vec3 wr, vec3 axle, float rough) {
	vec3 dw = fwidth(wr); // how far the mirrored view swings within a pixel: picks the mip, so curved panels do not shimmer
	if (refl_env.x <= 0.0 || wr.y < -0.05) return vec4(0.0);
	vec2 r = normalize(axle.xz); float s = dot(wr.xz, r); float t = refl_env.z / max(abs(s), 0.03); // metres to the wall
	float h = (0.8 + wr.y * t) / refl_env.w; float a = refl_env.x * (1.0 - smoothstep(0.86, 1.0, h)) * (1.0 - 0.5 * smoothstep(60.0, 200.0, t));
	if (h > 1.0) { // over the walls: treetops leaning in from both sides, a gap of sky in the middle. This is what the rear window shows the chase camera
		t = refl_env.w * 0.8 / wr.y; float x = abs(s) * t / refl_env.z; // 0 above the middle of the road, 1 at the walls
		h = 0.93 - 0.75 * min(x * 1.5, 1.0); a = refl_env.x * (1.0 - smoothstep(0.75, 1.0, x)) * smoothstep(0.0, 0.08, x);
	}
	float u = (refl_env.y + dot(wr.xz, vec2(r.y, -r.x)) * t) / (refl_env.w * 4.0) + step(s, 0.0) * 0.47;
	vec4 c = textureLod(refl_strip, vec2(u, 1.0 - clamp(h, 0.01, 0.99)), clamp(max(log2(max(length(dw) * t * 256.0 / refl_env.w, 0.001)) + 0.5, REFL_SOFT) + rough * 9.0, 0.0, 6.5));
	c.a *= a; return c;
}
#define GROUND_REFLECTION(nn, ao_term) { \
	vec3 wn = mat3(INV_VIEW_MATRIX) * (nn); \
	vec3 wr = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, nn); \
	float w0 = 0.03 + ROUGHNESS * 0.6; \
	float below = 1.0 - smoothstep(-w0, w0, wr.y + 0.01); \
	vec4 bs = beside(wr, MODEL_MATRIX[0].xyz, ROUGHNESS); float ba = bs.a * (1.0 - below); \
	RADIANCE = vec4(mix(bs.rgb * ground_light * 4.5, ground_light * mix(1.0, 0.55, clamp(-wr.y * 1.6, 0.0, 1.0)), below / max(below + ba, 0.001)), below + ba); \
	EMISSION += ALBEDO * (1.0 - METALLIC) * ground_light * (0.5 - 0.5 * wn.y) * (ao_term); \
}

// widen the highlight where the surface turns within a pixel, so thin edges do not sparkle
float aa_rough(float r, vec3 n) { vec3 d = fwidth(n); return min(1.0, sqrt(r * r + min(dot(d, d) * 0.7, 0.36))); }
