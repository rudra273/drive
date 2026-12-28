// Instance level of detail: each lod mesh is drawn for every instance of the nearby cells and collapses outside its own range.
uniform float lod_lo = 0.0; uniform float lod_hi = 100.0; uniform float lod_last = 0.0; // last lod shrinks away instead of popping
uniform float lod_fade = 0.0; // metres over which two lods dissolve into each other in front of the switch; 0 = switch at once
// Dissolve: x = scale, y = share of the pixels to leave out: positive on the way out, negative on the way in (the two are each other's complement)
vec2 lod_dissolve(vec3 o, vec3 cam) {
	float d = distance(o, cam); float fi = min(lod_fade, lod_lo * 0.2); float fo = min(lod_fade, lod_hi * 0.2); // short close by, where the dots would show
	if (d < lod_lo - fi || d >= lod_hi) return vec2(0.0);
	if (d < lod_lo) return vec2(1.0, -clamp((lod_lo - d) / fi, 0.001, 0.999));
	if (lod_last > 0.5) return vec2(1.0 - smoothstep(lod_hi * 0.86, lod_hi, d), 0.0);
	return vec2(1.0, fo > 0.0 ? clamp(1.0 - (lod_hi - d) / fo, 0.0, 0.999) : 0.0);
}
float lod_noise(vec2 px) { return fract(52.9829189 * fract(dot(floor(px), vec2(0.06711056, 0.00583715)))); }
bool lod_out(float f, float n) { return f > 0.0 ? n < f : (f < 0.0 && n >= 1.0 + f); }
float lod_scale(vec3 o, vec3 cam) { float d = distance(o, cam); if (d < lod_lo || d >= lod_hi) return 0.0; return lod_last > 0.5 ? 1.0 - smoothstep(lod_hi * 0.86, lod_hi, d) : 1.0; }
