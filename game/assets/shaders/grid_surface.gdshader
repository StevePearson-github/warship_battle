shader_type spatial;
render_mode cull_back;
// A 10x10 pegboard surface. UV (0..1) maps across the whole grid.
// mode 0 = own ocean (animated blue plastic water), 1 = target board (dark tactical).

uniform int mode = 0;
uniform vec4 base_color : source_color = vec4(0.03, 0.22, 0.42, 1.0);
uniform vec4 deep_color : source_color = vec4(0.01, 0.08, 0.2, 1.0);
uniform vec4 line_color : source_color = vec4(0.45, 0.85, 1.0, 1.0);
uniform float line_glow = 0.6;
uniform vec2 hover_cell = vec2(-1.0, -1.0);
uniform vec4 hover_color : source_color = vec4(0.2, 1.0, 0.6, 1.0);
uniform float hover_strength = 0.0;
// Up to 5 highlighted cells (placement ghost) packed as rect: x0,y0,x1,y1 (inclusive cells).
uniform vec4 ghost_rect = vec4(-1.0, -1.0, -2.0, -2.0);
uniform vec4 ghost_color : source_color = vec4(0.2, 1.0, 0.5, 1.0);
uniform float scan_speed = 0.25;
uniform float pulse = 0.0;  // global flash 0..1 (impacts)

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec2 g = UV * 10.0;
	vec2 cell = floor(g);
	vec2 f = fract(g);
	// Grid lines.
	vec2 d = min(f, 1.0 - f);
	float lw = fwidth(g.x) * 1.2 + 0.012;
	float line = 1.0 - smoothstep(0.0, lw, min(d.x, d.y));
	// Peg hole in each cell centre.
	float r = length(f - 0.5);
	float hole = 1.0 - smoothstep(0.085, 0.085 + fwidth(g.x) * 1.5, r);
	float hole_rim = smoothstep(0.08, 0.1, r) * (1.0 - smoothstep(0.1, 0.13, r));

	vec3 col;
	float rough;
	if (mode == 0) {
		float t = TIME * 0.15;
		float n = noise(UV * 6.0 + vec2(t, t * 0.7)) * 0.6 + noise(UV * 17.0 - vec2(t * 1.3, t)) * 0.4;
		col = mix(deep_color.rgb, base_color.rgb, 0.55 + 0.45 * n);
		float caust = pow(noise(UV * 24.0 + vec2(TIME * 0.2, -TIME * 0.17)), 6.0) * 0.6;
		col += vec3(0.25, 0.55, 0.7) * caust;
		rough = 0.18;
	} else {
		col = deep_color.rgb * (0.8 + 0.2 * noise(UV * 40.0));
		rough = 0.45;
		// Radar sweep.
		vec2 c = UV - 0.5;
		float ang = atan(c.y, c.x);
		float sweep = fract((ang / 6.28318) - TIME * scan_speed);
		col += line_color.rgb * pow(sweep, 18.0) * 0.12;
	}
	col = mix(col, col * 0.25, hole);
	col += vec3(0.6) * hole_rim * 0.08;
	vec3 emit = line_color.rgb * line * line_glow;

	// Hover crosshair.
	if (hover_cell.x >= 0.0) {
		float in_cell = step(hover_cell.x, cell.x) * step(cell.x, hover_cell.x) * step(hover_cell.y, cell.y) * step(cell.y, hover_cell.y);
		float row_col = max(step(abs(cell.x - hover_cell.x), 0.1), step(abs(cell.y - hover_cell.y), 0.1));
		float box = 1.0 - smoothstep(0.0, 0.06, min(d.x, d.y));
		emit += hover_color.rgb * hover_strength * (in_cell * (0.35 + box * 1.6) + row_col * 0.06);
	}
	// Placement ghost.
	if (cell.x >= ghost_rect.x && cell.x <= ghost_rect.z && cell.y >= ghost_rect.y && cell.y <= ghost_rect.w) {
		float box = 1.0 - smoothstep(0.0, 0.08, min(d.x, d.y));
		emit += ghost_color.rgb * (0.35 + box * 0.9);
	}
	emit += line_color.rgb * pulse * (0.06 + line * 1.2);

	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.6;
	EMISSION = emit;
}
