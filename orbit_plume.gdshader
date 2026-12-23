shader_type spatial;
render_mode unshaded,blend_add,cull_front,depth_draw_never,depth_test_disabled,shadows_disabled,fog_disabled;
// Exhaust in near vacuum, sunlit against a dark sky, as long lenses show it at twilight: a huge faint teardrop with its
// outline barely brighter than its middle, a streak of light down the axis, and a hard point of light at the bells.
// Drawn on the back of a box round it, so the camera may fly through. The vehicle's nose is +Y; metres throughout.
uniform sampler2D depth:hint_depth_texture,filter_nearest;
uniform sampler2D grain:repeat_enable,filter_linear_mipmap;
uniform vec2 size=vec2(520.,110.);  // length and greatest radius
uniform float mouth=5.;             // radius of the engine cluster
uniform float veil=1.;
uniform int steps=10;               // fewer on the light quality tiers
uniform float drift=1.;             // 0 holds the gas still (Reduced motion)
instance uniform float burn=1.;
varying vec3 eye;
varying vec3 hull;
void vertex(){
	// Measured from the bells; the box runs from .12 of the length ahead of them to its end.
	vec3 bells=vec3(0.,-size.x*.44,0.);
	eye=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz+bells;
	hull=VERTEX+bells;
}
void fragment(){
	vec3 ray=hull-eye;
	float far=length(ray);
	vec3 d=ray/far;
	// Stop at whatever solid stands in the way.
	float z=textureLod(depth,SCREEN_UV,0.).r;
	vec4 solid=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,z,1.);
	far=min(far,far*(solid.z/solid.w)/VERTEX.z);
	vec3 half_=vec3(size.y,size.x*.56,size.y);
	vec3 mid=vec3(0.,-size.x*.44,0.);
	vec3 a=(mid-half_-eye)/d, b=(mid+half_-eye)/d;
	vec3 lo=min(a,b);
	float near=max(0.,max(lo.x,max(lo.y,lo.z)));
	if(near>=far) discard;
	vec3 col=vec3(0.);
	// The veil: a rounded front just ahead of the bells, opening behind them.
	float step_=(far-near)/float(steps);
	float sum=0.;
	for(int i=0;i<steps;i++){
		vec3 p=eye+d*(near+step_*(float(i)+.5));
		float v=(mouth*2.-p.y)/size.x;
		if(v<=0.) continue;
		float wide=size.y*.92*pow(v,.5);
		float q=length(p.xz)/wide;
		float tail=max(0.,1.-v);
		sum+=(exp(-q*q*2.6)*.6+exp(-pow((q-.74)*5.,2.))*.15)*smoothstep(1.08,.62,q)*tail*tail/(wide+mouth*1.5);
	}
	// Where the sight line passes closest to the axis.
	float slant=max(1.-d.y*d.y,.015);
	float t=-dot(eye.xz,d.xz)/slant;
	float ahead=smoothstep(0.,40.,t)*smoothstep(-mouth,mouth,far-t);
	vec3 c=eye+d*t;
	float off=length(c.xz);
	float back=mouth*.4-c.y;
	float v=clamp(back/size.x,0.,1.);
	float flow=texture(grain,vec2(atan(c.x,c.z)*.32,v*1.6-TIME*.22*drift)).r;
	col+=vec3(.30,.55,1.)*sum*step_*veil*(.78+.44*flow);
	// The streak, with the standing shocks of the first few diameters.
	float r=mouth*.55+back*.055;
	float beam=exp(-off*off/(r*r))*exp(-v*4.5)*smoothstep(-mouth*.6,mouth*.5,back)/sqrt(slant);
	float shock=.7+2.6*pow(.5+.5*cos(back/mouth*1.35),5.)*exp(-back/mouth*.075);
	col+=mix(vec3(1.7,1.25,.85),vec3(.55,.75,1.),smoothstep(0.,.16,v))*beam*ahead*shock*(.30+1.1*exp(-back/mouth*.34));
	// Light of the engines, haloed in the gas round them.
	float t0=-dot(eye,d);
	float glow=length(eye+d*t0);
	// Gone before it meets the box it is drawn on.
	float room=1.-smoothstep(.45,.95,glow/min(size.y,size.x*.12));
	float seen=room*smoothstep(-mouth*2.,mouth,far-t0)*step(0.,t0);
	col+=(vec3(3.2,2.5,1.7)*exp(-pow(glow/(mouth*.9),2.))+vec3(.42,.42,.5)*exp(-glow/(mouth*2.6)))*seen;
	ALBEDO=col*burn;
}
