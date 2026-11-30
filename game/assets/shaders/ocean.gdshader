shader_type spatial;
render_mode cull_disabled, depth_draw_always;
// Gerstner-wave ocean. Must match OceanWaves.gd for buoyancy.

uniform vec4 wave_a = vec4(1.0, 0.3, 0.11, 110.0);  // dir.x, dir.y, steepness, wavelength
uniform vec4 wave_b = vec4(0.6, 1.0, 0.09, 64.0);
uniform vec4 wave_c = vec4(-0.4, 0.9, 0.07, 31.0);
uniform vec4 wave_d = vec4(0.9, -0.5, 0.05, 17.0);
uniform vec4 deep : source_color = vec4(0.01, 0.06, 0.1, 1.0);
uniform vec4 shallow : source_color = vec4(0.03, 0.22, 0.28, 1.0);
uniform vec4 foam_color : source_color = vec4(0.9, 0.95, 1.0, 1.0);
uniform vec3 sun_dir = vec3(0.5, 0.3, -0.8);
uniform vec4 sss_color : source_color = vec4(0.1, 0.5, 0.45, 1.0);
uniform sampler2D foam_noise : repeat_enable, filter_linear_mipmap;
uniform float wave_time = 0.0;

varying float v_height;
varying vec3 v_world;

vec3 gerstner(vec4 w, vec3 p, float t, inout vec3 tangent, inout vec3 binormal) {
	float k = 6.28318 / w.w;
	float c = sqrt(9.8 / k);
	vec2 d = normalize(w.xy);
	float f = k * (dot(d, p.xz) - c * t);
	float a = w.z / k;
	tangent += vec3(-d.x * d.x * (w.z * sin(f)), d.x * (w.z * cos(f)), -d.x * d.y * (w.z * sin(f)));
	binormal += vec3(-d.x * d.y * (w.z * sin(f)), d.y * (w.z * cos(f)), -d.y * d.y * (w.z * sin(f)));
	return vec3(d.x * (a * cos(f)), a * sin(f), d.y * (a * cos(f)));
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = wave_time;
	vec3 tangent = vec3(1, 0, 0);
	vec3 binormal = vec3(0, 0, 1);
	vec3 p = world;
	vec3 disp = vec3(0.0);
	disp += gerstner(wave_a, p, t, tangent, binormal);
	disp += gerstner(wave_b, p, t, tangent, binormal);
	disp += gerstner(wave_c, p, t, tangent, binormal);
	disp += gerstner(wave_d, p, t, tangent, binormal);
	VERTEX += disp;
	NORMAL = normalize(cross(binormal, tangent));
	v_height = disp.y;
	v_world = world + disp;
}

void fragment() {
	vec3 n = NORMAL;
	float fres = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 4.0);
	float crest = clamp(v_height / 2.2, 0.0, 1.0);
	vec3 col = mix(deep.rgb, shallow.rgb, crest * 0.8 + 0.1);
	// Subsurface glow on wave backs facing away from the sun.
	vec3 vdir = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float sss = pow(clamp(dot(vdir, -normalize(sun_dir)), 0.0, 1.0), 4.0) * crest;
	col += sss_color.rgb * sss * 0.6;
	// Foam on crests.
	vec2 fuv = v_world.xz * 0.07 + vec2(TIME * 0.01, TIME * 0.007);
	float fn = texture(foam_noise, fuv).r * 0.6 + texture(foam_noise, fuv * 3.7).r * 0.4;
	float foam = smoothstep(0.55, 0.8, crest * 0.85 + fn * 0.35) * smoothstep(0.35, 0.75, fn) * 0.75;
	col = mix(col, foam_color.rgb, foam);
	ALBEDO = col;
	ROUGHNESS = mix(0.03, 0.5, foam);
	SPECULAR = 0.55;
	METALLIC = 0.0;
	// Distance haze toward horizon is handled by environment fog.
	EMISSION = sss_color.rgb * sss * 0.15;
}
