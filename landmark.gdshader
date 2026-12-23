shader_type spatial;
render_mode cull_disabled;
// landmarks.glb (tools/landmarks.py). COLOR is the paint; UV.x is the part flag listed in that script, UV.y the way out along a membrane.
// Panel joints and dirt sit in the model's own space, so they turn with a spinning station.
uniform sampler2D stone:repeat_enable,filter_linear_mipmap_anisotropic;
uniform float motion=1.;
uniform float snowline=1e6; // world height above which snow lies on what faces the sky
instance uniform vec4 tint:source_color=vec4(1.);
instance uniform float phase=0.;
instance uniform float spin=0.;
varying vec3 op;
varying vec3 on;
varying float flag;
varying float reach;
varying vec2 sky; // up-facing, world height
// Width-aware line at the middle of a repeating cell: 1 on the joint, fading out before it can shimmer.
float joint(float x,float pitch,float half_width){
	float d=abs(fract(x/pitch+.5)-.5)*pitch;
	float w=fwidth(x);
	return (1.-smoothstep(half_width,half_width+w,d))*clamp(half_width*3./max(w,1e-4),0.,1.);
}
void vertex(){
	op=VERTEX;
	on=NORMAL;
	flag=UV.x;
	reach=UV.y;
	float t=TIME*motion+phase;
	float a=spin*t;
	mat2 turn=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	VERTEX.xy=turn*VERTEX.xy;
	NORMAL.xy=turn*NORMAL.xy;
	sky=vec2(normalize(mat3(MODEL_MATRIX)*NORMAL).y,(MODEL_MATRIX*vec4(VERTEX,1.)).y);
}
void fragment(){
	vec3 c=COLOR.rgb;
	vec3 n=abs(on);
	vec2 p=n.y>max(n.x,n.z)?op.xz:n.x>n.z?op.zy:op.xy;
	vec4 s=texture(stone,p*.21);
	float big=texture(stone,p*.027+.3).b;
	ALBEDO=c*(.82+.2*s.b+.25*(big-.5));
	ROUGHNESS=clamp(.42+.3*(big-.5)+.2*(s.b-.5),.2,.9);
	SPECULAR=.5;
	if(flag<.5){
		// ETFE pillow: milky, printed with a fine silver frit that thins inwards, the sky and the far rods showing through.
		float grime=smoothstep(.35,.75,big+.25*s.b)*(.25+.5*(1.-reach));
		vec3 film=mix(vec3(.72,.76,.76),tint.rgb,.34)*mix(1.,.72,grime);
		vec2 cell=fract(vec2(atan(op.z,op.x)*24./TAU*9.,reach*34.))-.5;
		float fade=clamp(1.-length(fwidth(op))*9.,0.,1.);
		float frit=mix(.35,1.-smoothstep(.2,.3,length(cell)),fade);
		ALBEDO=film*(.55+.3*frit);
		BACKLIGHT=film*(.62-.22*frit);
		ROUGHNESS=.28+.3*grime;
		SPECULAR=.45;
	} else if(flag<1.5){
		// Planting on the core: tufts of fern and bromeliad, darker in the hollows.
		float tuft=texture(stone,vec2(atan(op.z,op.x)*.6,op.y*.31)).r;
		float fine=texture(stone,vec2(atan(op.z,op.x)*1.9,op.y*1.1)).g;
		ALBEDO=mix(vec3(.035,.06,.025),mix(vec3(.10,.17,.05),vec3(.20,.21,.08),big),smoothstep(.3,.75,tuft*.6+fine*.5));
		ROUGHNESS=.85;
		SPECULAR=.15;
		BACKLIGHT=vec3(.03,.05,.01);
	} else if(flag>2.1&&flag<2.3){
		// Reflector: 24 sectors in five rings of bolted panels.
		float r=length(op.xy);
		float seam=max(joint(atan(op.y,op.x)*r,r*TAU/24.,.022),joint(r-1.2,2.2,.022));
		float tone=fract(sin(dot(vec2(floor(atan(op.y,op.x)/TAU*24.),floor((r-1.2)/2.2)),vec2(12.9,78.2)))*43758.5);
		ALBEDO*=(.95+.07*tone)*(1.-.6*seam);
		ROUGHNESS=.5+.08*tone;
	} else if(flag>2.3&&flag<2.5){
		// Solar cells under glass.
		float r=length(op.xy);
		float grid=max(joint(op.x,.42,.01),joint(op.y,.42,.01));
		ALBEDO=mix(c,vec3(.45,.47,.5),grid*.6);
		METALLIC=.5;
		ROUGHNESS=.16;
	} else if(flag>2.9&&flag<3.5){
		EMISSION=c*4.*(.35+.65*step(.5,fract(TIME*motion*.6+phase)));
	} else if(flag>3.5&&flag<4.5){
		ALBEDO=vec3(.03);
		EMISSION=c*1.5;
		ROUGHNESS=.1;
	} else if(flag>4.5){
		EMISSION=mix(c,tint.rgb,.7)*3.2;
	}
	float snow=smoothstep(snowline-15.,snowline+20.,sky.y);
	if(snow>0.){
		float up=FRONT_FACING?sky.x:-sky.x;
		snow*=smoothstep(.3,.62,up+(s.b-.5)*.5+(big-.5)*.4)*(flag>2.3&&flag<2.5?.75:1.);
		ALBEDO=mix(ALBEDO,vec3(.86,.9,.96),snow);
		ROUGHNESS=mix(ROUGHNESS,.6,snow);
		METALLIC*=1.-snow;
		BACKLIGHT*=1.-.7*snow;
	}
	if(!FRONT_FACING) NORMAL=-NORMAL;
}
