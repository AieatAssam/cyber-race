shader_type spatial;
render_mode cull_disabled;

varying vec3 leaf_col;
varying vec2 leaf_uv;
varying float dapple;
varying float sunward;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	leaf_col = COLOR.rgb;
	leaf_uv = UV;
	dapple = 0.5 + 0.5 * sin(dot(world, vec3(1.15, 1.85, 0.95)) + n.x * 2.4 + n.z * 2.9);
	sunward = 0.5 + 0.5 * dot(n, normalize(vec3(0.4, 0.84, 0.31)));

	float cam_dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float dist_damp = smoothstep(55.0, 18.0, cam_dist);
	float tip_flex = mix(0.25, 1.0, UV.x);
	float gust = sin(TIME * 1.65 + world.x * 0.61 + world.z * 0.43)
	           + 0.45 * sin(TIME * 3.1 + world.y * 1.3 + dapple * 3.14);
	VERTEX.xz += vec2(0.032, 0.021) * gust * tip_flex * dist_damp * (0.55 + 0.45 * UV.y);
	VERTEX.y += 0.011 * gust * tip_flex * dist_damp * UV.x;
}

#include "res://lod.gdshaderinc"

void fragment() {
	if (lod_hidden(FRAGCOORD.xy, CAMERA_POSITION_WORLD)) discard;
	vec3 up = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	vec3 base_n = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = normalize(base_n + 0.28 * up);

	vec3 tip_col = mix(leaf_col, leaf_col * vec3(1.24, 1.34, 0.78) + vec3(0.04, 0.055, 0.0), leaf_uv.x * (0.45 + 0.55 * sunward));
	vec3 dapple_col = mix(tip_col * 0.88, tip_col * vec3(1.08, 1.12, 0.94), dapple);

	float canopy_ao = mix(0.50, 1.0, clamp(leaf_uv.y, 0.0, 1.0));
	ALBEDO = dapple_col * 1.48 * canopy_ao * (0.68 + 0.50 * sunward);
	AO = canopy_ao;

	float base_rough = clamp(0.48 + 0.25 * (1.0 - leaf_uv.x), 0.45, 0.82);
	float n_grad = length(fwidth(NORMAL));
	ROUGHNESS = clamp(max(base_rough, smoothstep(0.06, 0.42, n_grad) * 0.92), 0.45, 0.94);

	BACKLIGHT = ALBEDO * vec3(2.0, 2.4, 0.95) * mix(0.50, 1.0, leaf_uv.x);
	EMISSION = ALBEDO * 0.14 * (0.62 + 0.38 * leaf_uv.y)
	         + ALBEDO * vec3(0.06, 0.11, 0.08) * sunward;
}
