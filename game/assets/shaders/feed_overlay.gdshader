shader_type canvas_item;
// Tactical camera-feed overlay: scanlines, vignette, grain, corner brackets, crosshair.

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 uv = UV;
	vec2 px = 1.0 / SCREEN_PIXEL_SIZE;
	float scan = sin(uv.y * px.y * 1.5) * 0.5 + 0.5;
	float a = scan * 0.07;
	float vig = smoothstep(0.35, 0.95, length(uv - 0.5) * 1.25);
	a += vig * 0.55;
	a += (hash(uv * px + TIME) - 0.5) * 0.06;
	// Corner brackets.
	vec2 m = vec2(0.035, 0.06);
	vec2 d = min(uv, 1.0 - uv);
	float br = 0.0;
	float th = 0.003;
	float len = 0.06;
	if ((d.x < m.x + th && d.x > m.x && d.y > m.y && d.y < m.y + len) || (d.y < m.y + th * 1.7 && d.y > m.y && d.x > m.x && d.x < m.x + len * 0.6)) br = 1.0;
	// Centre crosshair.
	vec2 c = (uv - 0.5) * vec2(px.x / px.y, 1.0);
	float ch = 0.0;
	if ((abs(c.y) < 0.0012 && abs(c.x) > 0.02 && abs(c.x) < 0.06) || (abs(c.x) < 0.0012 && abs(c.y) > 0.02 && abs(c.y) < 0.06)) ch = 1.0;
	vec3 col = mix(vec3(0.0), vec3(1.0), max(br, ch));
	COLOR = vec4(col, clamp(max(a, max(br, ch) * 0.8), 0.0, 1.0));
}
