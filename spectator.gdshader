shader_type spatial;

uniform int fabric;
varying vec3 coat;
varying vec3 local;
varying vec2 style_hash;

vec2 rot2d(vec2 p, float a) {
	float c = cos(a), s = sin(a);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

void vertex() {
	float phase = INSTANCE_CUSTOM.a;
	local = VERTEX;
	coat = INSTANCE_CUSTOM.rgb;
	float h1 = fract(sin(dot(coat, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float h2 = fract(sin(h1 * 91.7 + abs(phase) * 19.31) * 24634.6345);
	style_hash = vec2(h1, h2);

	float h = VERTEX.y;
	if (phase < 0.0) {
		float travel = fract(TIME * 0.066 - phase);
		float gait = TIME * 6.22 - phase * 8.0;
		float side = VERTEX.x < 0.0 ? -1.0 : 1.0;
		float leg_phase = gait + (VERTEX.x < 0.0 ? 3.14159265 : 0.0);
		float swing = sin(leg_phase);
		float vel = cos(leg_phase);

		// Separate arms (outer X, y > 0.68) from legs/lower coat (inner X, y < 0.88).
		float arm_mask = smoothstep(0.185, 0.22, abs(VERTEX.x))
		               * smoothstep(1.40, 1.32, h)
		               * smoothstep(0.66, 0.73, h);
		float leg_mask = smoothstep(0.88, 0.78, h)
		               * (1.0 - smoothstep(0.18, 0.22, abs(VERTEX.x)))
		               * smoothstep(0.015, 0.04, abs(VERTEX.x));

		// Pivot thigh from hip (y = 0.88) and bend knee below y = 0.48 (shin kicks back).
		float hip_ang = 0.36 * swing * leg_mask;
		vec2 hip_yz = VERTEX.yz - vec2(0.88, 0.0);
		vec2 leg_yz = rot2d(hip_yz, -hip_ang) + vec2(0.88, 0.0);
		if (h < 0.48 && leg_mask > 0.01) {
			float knee_mask = smoothstep(0.48, 0.36, h) * leg_mask;
			float knee_ang = (0.56 * max(0.0, vel) + 0.22 * max(0.0, -swing)) * knee_mask;
			vec2 knee_pivot = rot2d(vec2(0.48 - 0.88, 0.0), -hip_ang) + vec2(0.88, 0.0);
			leg_yz = rot2d(leg_yz - knee_pivot, knee_ang) + knee_pivot;
		}
		VERTEX.yz = mix(VERTEX.yz, leg_yz, leg_mask);

		// Counter-swing arms from shoulder (y = 1.36).
		if (arm_mask > 0.01) {
			float arm_ang = -0.32 * sin(gait) * side * arm_mask;
			vec2 arm_yz = rot2d(VERTEX.yz - vec2(1.36, 0.0), -arm_ang) + vec2(1.36, 0.0);
			VERTEX.yz = mix(VERTEX.yz, arm_yz, arm_mask);
		}

		// Subtle stride bounce and torso counter-twist.
		VERTEX.y += 0.018 * (1.0 - cos(2.0 * gait));
		float twist = 0.05 * sin(gait) * smoothstep(0.90, 1.38, h) * (1.0 - arm_mask);
		VERTEX.xz = rot2d(VERTEX.xz, twist);

		float dir_flip = travel < 0.5 ? 1.0 : -1.0;
		VERTEX.xz *= dir_flip;
		NORMAL.xz *= dir_flip;
		VERTEX.z += 10.0 - 40.0 * abs(travel - 0.5);
	} else {
		VERTEX.x += h * 0.022 * sin(TIME * 2.9 + phase);
		VERTEX.y += smoothstep(0.8, 1.93, h) * 0.048 * sin(phase + TIME * 5.1);
	}
}

void fragment() {
	vec3 skin = mix(vec3(0.20, 0.092, 0.062), vec3(0.76, 0.49, 0.36), clamp(coat.b * 1.08, 0.0, 1.0));
	// Most of a real crowd wears black, navy, grey, denim, khaki and white; one coat in four is loud.
	float pick = fract(style_hash.y * 7.13 + style_hash.x * 3.7);
	vec3 plain = pick < 0.24 ? vec3(0.018, 0.019, 0.022) : (pick < 0.42 ? vec3(0.022, 0.034, 0.070)
	           : (pick < 0.56 ? vec3(0.12, 0.125, 0.13) : (pick < 0.68 ? vec3(0.21, 0.165, 0.105)
	           : (pick < 0.80 ? vec3(0.055, 0.068, 0.038) : (pick < 0.91 ? vec3(0.52, 0.51, 0.48) : vec3(0.16, 0.028, 0.022))))));
	vec3 coat_col = mix(plain, coat, step(0.74, fract(style_hash.x * 5.3 + style_hash.y)));
	vec3 denim_col = mix(vec3(0.032, 0.045, 0.078), vec3(0.072, 0.088, 0.115), style_hash.y);
	vec3 hair_col = mix(vec3(0.024, 0.018, 0.020), vec3(0.11, 0.062, 0.038), smoothstep(0.55, 0.98, style_hash.x));
	vec3 silk_col = mix(plain.brg * 0.8 + vec3(0.05), vec3(0.72, 0.70, 0.68), step(0.72, style_hash.y));

	ALBEDO = fabric == 0 ? coat_col
	       : (fabric == 1 ? skin
	       : (fabric == 2 ? denim_col
	       : (fabric == 3 ? hair_col : silk_col)));

	// Subtle per-instance jacket accents (solid, hem piping, shoulder yoke, or lapel trim).
	if (fabric == 0) {
		float pat = style_hash.x;
		vec3 accent = mix(ALBEDO * 0.68, silk_col * 0.85, 0.55);
		if (pat > 0.40 && pat < 0.62) {
			// Subtle lower-hem or collar piping
			float trim = smoothstep(0.025, 0.005, abs(local.y - 0.86)) * step(0.80, local.y);
			ALBEDO = mix(ALBEDO, accent, trim * 0.65);
		} else if (pat >= 0.62 && pat < 0.82) {
			// Subtle tonal shoulder yoke
			float yoke = smoothstep(1.27, 1.32, local.y) * smoothstep(1.48, 1.43, local.y);
			ALBEDO = mix(ALBEDO, ALBEDO * 0.74 + coat.brg * 0.10, yoke * 0.55);
		} else if (pat >= 0.82) {
			// Subtle front placket / lapel edge accent
			float lapel = smoothstep(0.028, 0.008, abs(abs(local.x) - 0.045))
			            * step(0.07, local.z) * step(1.02, local.y) * step(local.y, 1.40);
			ALBEDO = mix(ALBEDO, accent, lapel * 0.55);
		}
	}

	// Folds gather at the elbows, waist and knees and run diagonally; knit and weave break up the flat fill.
	if (fabric == 0 || fabric == 2 || fabric == 4) {
		float near = 1.0 - smoothstep(9.0, 38.0, length(VERTEX));
		float seed = style_hash.x * 40.0;
		float pull = exp(-pow((local.y - 1.02) * 5.0, 2.0)) + exp(-pow((local.y - 0.50) * 6.0, 2.0)) + 0.35;
		float around = atan(local.z, local.x);
		// Diagonal pulls whose spacing drifts, so they never line up into bands.
		float run = around * 4.0 + local.y * 21.0 + seed + 2.0 * sin(local.y * 11.0 + around * 2.0 + seed);
		float cross_run = local.y * 33.0 - around * 3.0 + 2.6 * sin(around * 2.0 + local.y * 7.0 + seed * 1.7);
		vec2 bend = vec2(cos(run), 0.6 * cos(cross_run));
		float crease = 0.5 + 0.35 * sin(run) + 0.15 * sin(cross_run);
		NORMAL = normalize(NORMAL + vec3(bend.x * 0.26, bend.y * 0.20, 0.0) * pull * near);
		ALBEDO *= mix(1.0, 0.80 + 0.34 * crease, near * min(pull, 1.0));
		ALBEDO *= mix(1.0, 0.9 + 0.2 * sin(local.y * 900.0) * sin(around * 160.0), near * (1.0 - smoothstep(0.0004, 0.002, fwidth(local.y))));
	}
	// Bodies shade themselves: under the arms, between the legs and below a hem.
	float shade = mix(0.55, 1.0, smoothstep(0.0, 0.95, local.y)) * mix(0.72, 1.0, smoothstep(0.02, 0.16, length(local.xz)));
	ALBEDO *= shade;
	AO = shade;

	ROUGHNESS = fabric == 4 ? 0.52
	          : (fabric == 3 ? 0.54
	          : (fabric == 2 ? 0.82
	          : (fabric == 1 ? 0.62 : 0.62)));

	if (fabric == 1) {
		BACKLIGHT = skin * vec3(0.55, 0.28, 0.20);
	}

	float rim = pow(1.0 - max(0.0, dot(NORMAL, VIEW)), 3.0);
	EMISSION = ALBEDO * 0.08
	         + mix(vec3(0.026, 0.27, 0.44), vec3(0.56, 0.042, 0.19), smoothstep(-0.3, 0.3, NORMAL.x))
	           * rim * (fabric == 1 ? 0.10 : 0.16);
}
