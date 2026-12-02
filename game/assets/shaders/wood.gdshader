shader_type spatial;
// Procedural dark walnut tabletop.
uniform vec4 dark : source_color = vec4(0.09, 0.045, 0.022, 1.0);
uniform vec4 light : source_color = vec4(0.26, 0.13, 0.06, 1.0);
uniform float scale = 1.6;
uniform float rough_mul = 1.0;   // < 1 = glossier (Ultra: reflective table)

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; } return v; }

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = wp.xz * scale;
	float warp = fbm(p * vec2(0.6, 3.0)) * 2.0;
	float rings = sin((p.y * 7.0 + warp * 4.0)) * 0.5 + 0.5;
	float grain = fbm(p * vec2(1.5, 60.0));
	float planks = step(0.985, fract(wp.x * 0.9));
	vec3 col = mix(dark.rgb, light.rgb, rings * 0.55 + grain * 0.45);
	col *= 1.0 - planks * 0.6;
	ALBEDO = col;
	ROUGHNESS = mix(0.32, 0.55, grain) * rough_mul;
	SPECULAR = 0.45;
	CLEARCOAT = 0.4;
	CLEARCOAT_ROUGHNESS = 0.25;
}
