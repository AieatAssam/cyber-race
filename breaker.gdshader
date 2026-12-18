// The storm breaker (kit mesh "Breaker"). Body: UV.y runs along the profile (0 back slope,
// .4 crest, .6 lip tip, .75-1 concave face), UV.x along the wave. Foam: a lumpy ribbon over
// the crest and lip, UV.x across it (0 behind the crest, 1 at the lip), UV.y along the wave;
// eroded with noise so it reads as torn whitewater, not a solid strip.
shader_type spatial;
render_mode cull_disabled;
uniform bool foam=false;
uniform float flash=0.;

float h(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float n2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
float fbm(vec2 p){return n2(p)*.55+n2(p*2.3+7.)*.3+n2(p*5.1+3.)*.15;}

void fragment(){
	vec3 white=vec3(.84,.89,.91);
	if(foam){
		float u=UV.x, z=UV.y;
		float n=fbm(vec2(z*60.,u*4.-TIME*1.4));
		float fine=n2(vec2(z*260.,u*14.-TIME*3.));
		// dense along the crest, torn into strands toward both edges and the tapered ends
		float core=1.-abs(u-.5)*1.7;
		float ends=smoothstep(0.,.08,z)*smoothstep(1.,.92,z);
		float a=smoothstep(.05,.3,(core+n*.9-.45)*ends+fine*.12);
		if(a<.04) discard;
		ALBEDO=white*(.78+.22*n);
		ALPHA=a;
		ROUGHNESS=.9;
		SPECULAR=.2;
		EMISSION=vec3(.5,.62,.8)*flash*1.5*a;
	}else{
		float t=UV.y, z=UV.x;
		vec3 deep=vec3(.01,.06,.055), glass=vec3(.05,.3,.25);
		// thin water at the crest and the lip lets the light through: bottle green
		float thin=smoothstep(.28,.42,t)*(1.-smoothstep(.6,.74,t));
		vec3 c=mix(deep,glass,thin);
		// foam lines dragged up the concave face, and patchy foam on the back slope
		float face=smoothstep(.74,.8,t)*(1.-smoothstep(.97,1.,t));
		float st=n2(vec2(z*140.,t*2.5-TIME*.5))*fbm(vec2(z*40.,t*6.));
		float streak=smoothstep(.32,.55,st)*face;
		float back=(1.-smoothstep(.12,.3,t))*smoothstep(.55,.8,fbm(vec2(z*50.,t*10.+TIME*.25)));
		float m=max(streak*.85,back*.55);
		ALBEDO=mix(c,white,m);
		ROUGHNESS=mix(.18,.85,m);
		SPECULAR=.4;
		// backlit translucency through the thin crest and lip
		EMISSION=vec3(.3,.42,.6)*flash*(.15+m)+glass*thin*(1.-m)*.5;
	}
}
