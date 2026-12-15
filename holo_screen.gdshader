shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform sampler2D screen_tex : filter_linear;
uniform vec4 uv_rect = vec4(0., 0., 1., 1.);
uniform float brightness = 1.35;
uniform float tilt_glow = 0.0;
uniform float curve_alpha = 1.0;

void fragment() {
	vec2 suv = uv_rect.xy + UV * uv_rect.zw;
	vec4 tex = texture(screen_tex, suv);

	// Subtle horizontal chromatic dispersion along the panel without blurring text.
	float chroma_off = 0.0012 * uv_rect.zw.x;
	float r_ch = texture(screen_tex, suv + vec2(chroma_off, 0.0)).r;
	float b_ch = texture(screen_tex, suv - vec2(chroma_off, 0.0)).b;
	vec3 chroma = vec3(mix(tex.r, r_ch, 0.20 * tex.a), tex.g, mix(tex.b, b_ch, 0.20 * tex.a));

	// Crisp subtle horizontal holographic scanlines damped by fwidth for zero shimmer.
	float scan_freq = 136.0;
	float fw = fwidth(UV.y) * scan_freq;
	float scan_damp = 1.0 - smoothstep(0.18, 0.52, fw);
	float scan = 1.0 - 0.075 * scan_damp * (0.5 + 0.5 * sin(UV.y * scan_freq * 6.2831853));

	// Soft vignette fade at quad borders and delicate cyan bezel glow inside the rim.
	vec2 edge = min(UV, 1.0 - UV);
	float min_edge = min(edge.x, edge.y);
	float border_fade = smoothstep(0.0, 0.045, edge.x) * smoothstep(0.0, 0.055, edge.y);
	float bezel_rim = smoothstep(0.085, 0.016, min_edge) * smoothstep(0.0, 0.018, min_edge);

	// Subtle pulse when tilt_glow > 0 (e.g. overboost, drift tier, or airbrake alert).
	float tg = clamp(tilt_glow, 0.0, 1.5);
	float pulse = 1.0 + 0.14 * tg * (0.5 + 0.5 * sin(TIME * 7.5));

	vec3 holo_cyan = vec3(0.28, 0.92, 1.0);
	vec3 col = (chroma * scan + holo_cyan * bezel_rim * (0.14 + 0.22 * tg)) * brightness * pulse;
	float alpha = clamp((tex.a + bezel_rim * (0.16 + 0.18 * tg)) * border_fade * curve_alpha, 0.0, 1.0);

	ALBEDO = col;
	ALPHA = alpha;
}
