shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, fog_disabled;

uniform vec4 tint : source_color;
uniform float power;
uniform float clock_s;
instance uniform float phase;
varying vec3 entry;
varying vec3 eye;

void vertex() {
	entry = VERTEX;
	eye = inverse(MODELVIEW_MATRIX)[3].xyz;
}

// Integrate a luminous gas inside a unit box. Local +Z points aft.
void fragment() {
	vec3 ray = normalize(entry-eye);
	vec3 exit_t = (step(vec3(0.),ray)-.5-entry)/(ray+vec3(.00001));
	float ds = max(0.,min(exit_t.x,min(exit_t.y,exit_t.z)))/16.;
	vec3 p = entry + ray*ds*.5;
	vec3 light = vec3(0.);
	for (int i=0; i<16; i++) {
		float z = p.z+.5;
		float flow = 24.*z-clock_s*21.+phase;
		vec2 q = p.xy + z*.037*vec2(sin(flow),cos(flow*1.32));
		float r2 = dot(q,q);
		// Stationary compression cells under a faster moving shear layer.
		float shock = .5+.5*cos(29.*z+.35*sin(flow));
		float w = .095+.07*shock+.038*z;
		float core = exp(-r2/(w*w));
		float halo = exp(-r2*18.)*(.83+.17*sin(flow+q.x*21.));
		float flame = (1.-smoothstep(.05,.99,z))*(1.-z*.68);
		light += flame*(tint.rgb*(halo*.95+core*2.) +
			vec3(.77,.91,1.)*core*core*(.92+shock*3.6));
		p += ray*ds;
	}
	ALBEDO = light*ds*power*2.6;
	ALPHA = 1.;
}
