shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform vec4 tint : source_color = vec4(0.35, 0.85, 1.0, 1.0);
uniform float intensity : hint_range(0.0, 2.0) = 0.0;
uniform float speed = 16.0;

void fragment() {
	float v = UV.y;
	float u = UV.x * 6.2831853;
	float axial = smoothstep(0.0, 0.10, v) * pow(max(1.0 - v, 0.0), 1.85);
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.35);
	float wave_a = 0.5 + 0.5 * sin(v * 24.0 - TIME * speed + sin(u * 2.0 + TIME * 4.5) * 1.4);
	float wave_b = 0.5 + 0.5 * cos(v * 39.0 - TIME * (speed * 1.37) - u * 3.0);
	float turbulence = 0.42 + 0.58 * (wave_a * 0.65 + wave_b * 0.35);
	float core = smoothstep(0.55, 0.0, v) * 0.65;
	float alpha = clamp(axial * edge * turbulence * intensity, 0.0, 1.0);
	ALBEDO = tint.rgb * (1.25 + core * 1.4) + vec3(0.18, 0.22, 0.26) * core;
	ALPHA = alpha;
}
