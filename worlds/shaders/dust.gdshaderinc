// Colour of dusty air seen in direction d. The sky and everything that fades into it use the same function, so the horizon has no edge.
vec3 dust_tone(vec3 d, vec3 to_sun, vec3 col, vec3 lit) { float c = max(dot(d, to_sun), 0.0); c *= c; c *= c; float n = c * c; n *= n; return mix(col, lit, 0.45 * c + 0.50 * n * n); }
