shader_type spatial;
render_mode cull_disabled;
// landmarks.glb (tools/landmarks.py). COLOR is the paint; UV.x is the part flag listed in that script, UV.y the way up a petal.
// Panel joints and dirt sit in the model's own space, so they turn with a spinning station.
uniform sampler2D stone:repeat_enable,filter_linear_mipmap_anisotropic;
uniform float motion=1.;
instance uniform vec4 tint:source_color=vec4(1.);
instance uniform float phase=0.;
instance uniform float spin=0.;
varying vec3 op;
varying vec3 on;
varying float flag;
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
	float t=TIME*motion+phase;
	if(flag<.5) VERTEX.y+=UV.y*UV.y*.16*sin(t*1.1+VERTEX.x*.3+VERTEX.z*.2);
	float a=spin*t;
	mat2 turn=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	VERTEX.xy=turn*VERTEX.xy;
	NORMAL.xy=turn*NORMAL.xy;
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
		// Woven membrane: dye deepens towards the root, sun comes through, threads show close by.
		vec3 dye=mix(tint.rgb*tint.rgb,mix(tint.rgb,vec3(.8,.76,.7),.28),.3+.7*UV.y);
		float weave=max(joint(op.x+op.z,.22,.012),joint(op.x-op.z,.22,.012));
		ALBEDO=dye*c*(.62+.16*(s.b-.5))*(1.-.25*weave);
		BACKLIGHT=dye*c*.75;
		ROUGHNESS=.62;
		SPECULAR=.3;
		EMISSION=dye*.05;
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
	if(!FRONT_FACING) NORMAL=-NORMAL;
}
