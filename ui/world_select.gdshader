shader_type canvas_item;
// The land of the world picker with the chosen region lit and outlined. Beyond the picture (screens that are taller or wider) the sea goes on.
uniform sampler2D land : source_color, filter_linear_mipmap;
uniform sampler2D border : filter_linear; // see ui/src/world_map/land.py
uniform vec2 page = vec2(1600.0, 720.0);
uniform vec4 at = vec4(0.0, 0.0, 1600.0, 720.0); // where the picture lies on the page
uniform int region = -1;
uniform float glow = 1.0;
const vec3 DEEP = vec3(0.035, 0.16, 0.29); const vec3 ACCENT = vec3(1.0, 0.761, 0.102);
void fragment() {
	vec2 uv = (UV * page - at.xy) / at.zw; vec2 slack = (page - at.zw) * 0.5; vec2 inside = min(uv, 1.0 - uv) * at.zw;
	vec2 w2 = clamp(slack * 2.0, vec2(0.01), vec2(45.0)); vec2 sea = (1.0 - smoothstep(vec2(0.0), w2, inside)) * step(vec2(0.5), slack); // fades out where the page goes on
	vec3 c = mix(texture(land, clamp(uv, 0.0, 1.0)).rgb, DEEP, max(sea.x, sea.y));
	if (region >= 0) {
		vec2 cell = vec2(float(region % 2), float(region / 2)); vec2 h = vec2(0.5 / 600.0, 0.5 / 270.0);
		float d = (texture(border, (cell + clamp(uv, h, 1.0 - h)) / vec2(2.0, 5.0)).r - 0.5) * 28.0; // map pixels at 1200 x 540, inside is positive
		if (min(inside.x, inside.y) < 0.0) d = -14.0;
		float w = max(fwidth(d), 0.05);
		c *= mix(0.80, 1.12, smoothstep(-w, w, d));
		c = mix(c, ACCENT, 0.55 * glow * exp(-abs(d) * 0.42) * step(-13.0, d) * step(d, 13.0));
		c = mix(c, ACCENT, 1.0 - smoothstep(1.3 - w, 1.3 + w, abs(d)));
	}
	COLOR = vec4(c, 1.0);
}
