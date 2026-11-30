shader_type spatial;
render_mode unshaded;
// Out-of-focus "war room" wall display: glowing grid, sweeping radar, blips.
uniform vec4 tint : source_color = vec4(0.1, 0.55, 0.8, 1.0);
uniform float energy = 1.2;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 uv = UV * vec2(3.0, 1.2);
	vec2 g = fract(uv * 8.0);
	float grid = step(0.94, max(g.x, g.y));
	vec2 c = fract(uv) - 0.5;
	float ang = atan(c.y, c.x);
	float sweep = pow(fract(ang / 6.28318 - TIME * 0.12), 12.0) * step(length(c), 0.45);
	float ring = step(abs(length(c) - 0.3), 0.004) + step(abs(length(c) - 0.44), 0.004);
	vec2 cell = floor(uv * 8.0);
	float blip = step(0.97, hash(cell)) * (0.5 + 0.5 * sin(TIME * 2.0 + hash(cell) * 20.0));
	float v = grid * 0.25 + sweep * 0.6 + ring * 0.4 + blip;
	ALBEDO = tint.rgb * v * energy + tint.rgb * 0.03;
}
