shader_type spatial;
// orbit_ship.glb. COLOR is the paint, UV.x the finish, UV.y a random number per part, UV2 metres over the surface:
// 0 concrete, 1 ribbed siding, 2 shield panels, 3 light, 4 lit window, 5 foil blanket, 6 bare metal, 7 solar cells, 8 rubber and carbon, 9 lens.
uniform sampler2D grain:repeat_enable,filter_linear_mipmap_anisotropic; // smooth cloud noise
uniform sampler2D scuff:repeat_enable,filter_linear_mipmap_anisotropic; // concrete: fine marks
uniform float energy=3.2;
// Lamps of a gate in the last stretch burn amber, not cyan.
instance uniform float amber=0.;
varying flat float finish;
varying float part;
varying vec2 metres;
float line(float x,float width,float fw){
	// A groove `width` metres across, held at a pixel wide and faded out as it shrinks below one.
	float d=abs(fract(x-.5)-.5);
	return (1.-smoothstep(width,width+fw,d))*clamp(width*3./fw,0.,1.);
}
void vertex(){
	finish=floor(UV.x+.5);
	part=UV.y;
	metres=UV2;
}
void fragment(){
	vec2 p=metres+part*vec2(37.,19.);
	float fw=max(length(fwidth(metres)),1e-4);
	vec4 s=texture(scuff,p*.31);
	float broad=texture(grain,p*.043).r;
	float mid=texture(grain,p*.21).r;
	ALBEDO=COLOR.rgb;
	SPECULAR=.5;
	// Directions of growing metres across the surface.
	vec3 px=dFdx(VERTEX), py=dFdy(VERTEX);
	vec2 mx=dFdx(metres), my=dFdy(metres);
	float side=sign(mx.x*my.y-mx.y*my.x);
	vec3 along_x=normalize((px*my.y-py*mx.y)*side+vec3(1e-9));
	vec3 along_y=normalize((py*mx.x-px*my.x)*side+vec3(1e-9));
	if(finish<1.5){
		// Weather runs down both: rain streaks under every joint and grime gathered low on each lift.
		float run=texture(grain,vec2(metres.x*.23+part*5.,metres.y*.012)).r;
		float blot=texture(grain,p*.017).r;
		float dirt=smoothstep(.46,.78,run*.65+blot*.45);
		ALBEDO*=mix(vec3(1.),vec3(.56,.47,.38),dirt*.62)*mix(1.,.68+.64*s.b,finish>.5?.25:.5)*(.9+.2*fract(part*13.));
		if(finish>.5){
			// Folded sheet: ribs every 0.6 m, laps every 4.5 m.
			float u=metres.x/.6;
			float keep=1.-smoothstep(.12,.5,fwidth(u));
			float t_=abs(fract(u)-.5)*2.;
			float face=smoothstep(.30,.42,t_)*(1.-smoothstep(.58,.70,t_));
			NORMAL=normalize(NORMAL+along_x*face*sign(fract(u)-.5)*1.1*keep);
			float lap=line(metres.y/4.5,.004,fwidth(metres.y)/4.5+1e-4);
			ALBEDO*=(1.-.4*lap)*(1.-.18*smoothstep(.7,1.,t_)*keep);
			ROUGHNESS=.46+.25*dirt;
			METALLIC=.25;
		} else {
			float joint=max(line(metres.x/3.99,.003,fwidth(metres.x)/3.99+1e-4),line(metres.y/3.2,.004,fwidth(metres.y)/3.2+1e-4));
			ALBEDO*=(1.-.45*joint)*(.9+.35*(mid-.4));
			ROUGHNESS=.82-.12*dirt;
		}
	} else if(finish<2.5){
		// Painted aluminium: plates 1.2 m by .9 m with fasteners along the joints, yellowed and streaked by years of sun and plume.
		vec2 g=metres/vec2(1.2,.9);
		vec2 w=fwidth(g)+1e-4;
		float seam=max(line(g.x,.006,w.x),line(g.y,.008,w.y));
		vec2 near_=abs(fract(g-.5)-.5)*vec2(1.2,.9);
		vec2 along=abs(fract(metres/.15)-.5)*.15;
		float bolt=(1.-smoothstep(.010,.014+fw,length(vec2(min(near_.x,near_.y)-.05,near_.x<near_.y?along.y:along.x))))*(1.-smoothstep(.006,.022,fw));
		float plate=fract(sin(dot(floor(g)+part*7.,vec2(9.31,81.09)))*8231.);
		plate=mix(plate,.5,smoothstep(.2,1.2,max(w.x,w.y)));
		float wear=smoothstep(.42,.72,broad*.6+mid*.4);
		ALBEDO*=(.86+.16*plate)*(1.-.55*seam)*(1.-.3*bolt)*mix(vec3(1.),vec3(.80,.74,.65),wear*.55)*(.86+.28*s.b);
		ROUGHNESS=.46+.22*wear+.10*(s.b-.5)-.06*plate;
		METALLIC=.12;
		AO=1.-.5*seam;
	} else if(finish<3.5){
		vec3 c=mix(COLOR.rgb,vec3(1.,.21,.05),amber*step(COLOR.r,.5));
		// Brightest down the middle of the diffuser and rolling off at its edge.
		float face=clamp(dot(NORMAL,VIEW),0.,1.);
		ALBEDO=c*.3;
		EMISSION=c*energy*(.45+.75*face);
		ROUGHNESS=.25;
	} else if(finish<4.5){
		// A lit room behind glass: ceiling panels above, people and racks as darker shapes below.
		float v=fract(metres.y*.9+.5);
		float bay=fract(sin(floor(part*991.))*437.5);
		float shape=smoothstep(.35,.6,texture(grain,metres*.35+part*11.).r);
		ALBEDO=vec3(.015);
		EMISSION=COLOR.rgb*(.35+.9*step(.28,bay))*(.35+.65*shape)*(1.05+.6*v);
		ROUGHNESS=.06;
		SPECULAR=.8;
	} else if(finish<5.5){
		// Kapton blanket: crumpled facets that catch the sun, taped seams every half metre.
		vec2 q=p*1.9;
		vec2 a=texture(grain,q*.31).rg-.5;
		vec2 b=texture(grain,q*.97+a*.3).rg-.5;
		float keep=1.-smoothstep(.02,.16,fw);
		vec2 crease=(sign(a)*sqrt(abs(a))*.55+b*1.5)*keep;
		float seam=max(line(metres.x/.62,.012,fw/.62),line(metres.y/.62,.012,fw/.62));
		ALBEDO=COLOR.rgb*(.72+.5*(a.x+b.y+.5))*(1.-.35*seam);
		METALLIC=.85;
		ROUGHNESS=mix(.42,.27,keep);
		NORMAL=normalize(NORMAL+along_x*crease.x*.9+along_y*crease.y*.9);
	} else if(finish<6.5){
		ALBEDO*=.78+.35*s.b+.2*(mid-.5);
		METALLIC=.82;
		ROUGHNESS=.34+.3*(mid-.35)+.16*(s.b-.5);
	} else if(finish<7.5){
		// Cells 16 cm square under cover glass, busbars between strings of them.
		vec2 g=metres/.16;
		vec2 w=fwidth(g)+1e-4;
		float gap=max(line(g.x,.035,w.x),line(g.y,.035,w.y));
		float bus=max(line(metres.x/1.28,.014,fw/1.28),line(metres.y/1.28,.014,fw/1.28));
		float tint=mix(fract(sin(dot(floor(g),vec2(12.7,41.3)))*917.),.5,smoothstep(.2,.8,max(w.x,w.y)));
		float turn=1.-abs(dot(NORMAL,VIEW));
		float gold=step(COLOR.b,COLOR.r); // the telescope's cells have a brassy sheen
		ALBEDO=mix(mix(vec3(.010,.022,.085),vec3(.03,.05,.17),tint*.6+turn*.4),mix(vec3(.11,.062,.024),vec3(.36,.21,.07),tint*.45+turn*.55),gold)*(1.-.25*gap)+vec3(.30,.32,.36)*(gap*.25+bus*.5);
		METALLIC=.35;
		// The glass is a tight highlight, not CLEARCOAT: writing that anywhere makes every surface of the kit pay for it.
		ROUGHNESS=.13;
		SPECULAR=.75;
	} else if(finish<8.5){
		ALBEDO*=.8+.4*s.b;
		ROUGHNESS=.7;
	} else {
		float face=clamp(dot(NORMAL,VIEW),0.,1.);
		ALBEDO=mix(vec3(.05,.02,.10),COLOR.rgb*.25,face);
		ROUGHNESS=.05;
		METALLIC=.2;
		SPECULAR=.9;
	}
}
