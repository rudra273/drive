// City kit, shared code. Display (sRGB) space like world/shaders: textures are not decoded, output is not encoded.
uniform float lamps = 0.0;                                   // 0 day .. 1 night
uniform vec3 lamp_col = vec3(1.0, 0.76, 0.50);               // street lamps on walls and poles
uniform vec3 sky_top = vec3(0.30, 0.50, 0.78);               // fake reflections
uniform vec3 sky_hor = vec3(0.72, 0.80, 0.88);
uniform vec3 night_amb = vec3(0.092, 0.097, 0.134);           // city glow that reaches every wall at night
float h12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
// light of the street lamps at a height above the pavement, with soft pools along the street
float lamp_wall(float h, vec3 w) { return exp(-max(h - 1.5, 0.0) * 0.11) * (0.70 + 0.30 * sin(w.x * 0.224) * sin(w.z * 0.224 + 1.0)); }
