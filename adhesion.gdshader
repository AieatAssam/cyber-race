shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, shadows_disabled;
uniform float strength;
uniform float phase;
varying vec2 road;

void vertex(){
	road = VERTEX.xz + vec2(0.,.69);
}

void fragment(){
	// Broken field lines converge on the four tyre contact patches.
	vec2 p = abs(road) - vec2(.96, 1.49);
	float r = length(p);
	float gap = 1.0 - strength;
	float radius = .63 + gap * .38;
	float arc = abs(r - radius);
	float edge = max(.012, fwidth(r));
	float ring = 1.0 - smoothstep(.018, .018 + edge, arc);
	float sector = smoothstep(.06,.2,abs(p.y + .38*p.x));
	float wave = fract(phase + r * 1.86);
	float ripple = (1.0-smoothstep(.02,.10+edge,abs(wave-.5))) * smoothstep(.38,.68,r) * (1.0-smoothstep(.72,1.11,r));
	float field = sector * (ring + .48*ripple);
	float glow = exp(-6.0*arc) + .45*exp(-3.0*r);

	// A pair of thin ion filaments peel away from each rear tyre.
	float z = road.y - 1.49;
	float tail = smoothstep(.12,.62,z)*(1.0-smoothstep(.7,2.55,z));
	float bend = sin(z*11.0-phase*6.283) * .044 + sin(z*27.0-phase*12.566)*.018;
	float wire = abs(abs(p.x - .18 - bend) - (.11+.065*sin(z*6.0-phase*6.283)));
	float core = (1.0-smoothstep(.012,.044,wire))*tail;
	glow += tail*exp(-12.0*wire);
	ALBEDO = vec3(.025,.47,1.0)*glow + vec3(.48,1.94,2.7)*(field+core);
	ALPHA = strength;
}
