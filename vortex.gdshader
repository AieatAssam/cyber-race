shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

uniform float power;
uniform float clock_s;
uniform vec4 tone : source_color = vec4(1.);
instance uniform float phase;
varying float depth;

// Condensation off a wingtip: a unit plane turned to the eye about its long axis, +Z aft.
void vertex() {
	float z = VERTEX.z+.5;
	vec3 spine = (MODELVIEW_MATRIX*vec4(0.,0.,VERTEX.z,1.)).xyz;
	vec3 aft = normalize(MODELVIEW_MATRIX[2].xyz);
	vec3 across = normalize(cross(aft,spine));
	float sway = z*.035*sin(z*11.-clock_s*37.+phase);
	VERTEX = (inverse(MODELVIEW_MATRIX)*vec4(spine+across*(VERTEX.x*mix(.05,.2,z)+sway),1.)).xyz;
	depth = length(spine);
}

void fragment() {
	float z = UV.y;
	float x = UV.x*2.-1.;
	float flow = z*9.-clock_s*31.+phase;
	float wisps = .5+.28*sin(flow)+.22*sin(flow*2.37+x*1.9);
	float soft = exp(-x*x*5.)*(1.-x*x);
	ALBEDO = vec3(.62,.69,.76)*mix(vec3(1.),tone.rgb,.45);
	ALPHA = power*.26*soft*wisps*wisps*smoothstep(0.,.08,z)*(1.-z)*(1.-z)*smoothstep(3.,6.,depth);
}
