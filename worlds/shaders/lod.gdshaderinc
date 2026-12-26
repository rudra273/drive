// Instance level of detail: each lod mesh is drawn for every instance of the nearby cells and collapses outside its own range.
uniform float lod_lo = 0.0; uniform float lod_hi = 100.0; uniform float lod_last = 0.0; // last lod shrinks away instead of popping
float lod_scale(vec3 o, vec3 cam) { float d = distance(o, cam); if (d < lod_lo || d >= lod_hi) return 0.0; return lod_last > 0.5 ? 1.0 - smoothstep(lod_hi * 0.86, lod_hi, d) : 1.0; }
