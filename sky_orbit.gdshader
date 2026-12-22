shader_type sky;
#include "res://starfield.gdshaderinc"
uniform sampler2D earth : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D layers : filter_linear_mipmap, repeat_enable;
uniform sampler2D weather_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D moon_rock : source_color, filter_linear_mipmap, repeat_enable;
uniform float ascent;
uniform float longitude;
uniform float tilt;
uniform float eclipse;
const float tau = 6.283185307;

vec2 globe_uv(vec3 n) {
	return vec2(atan(n.x,n.z)/tau+.5,acos(clamp(n.y,-1.,1.))/3.1415927);
}

// Settlements by night: a fine grid of streets and points whose density follows the map, never a blob.
vec3 settlements(vec2 uv,float density,float ripple,vec2 warp,vec2 px){
	vec2 g=(uv+warp)*vec2(6400.,3200.);
	// Coarser grids with distance keep the points a few pixels wide up to the limb.
	g/=exp2(clamp(ceil(log2(length(px*vec2(6400.,3200.))*1.7)),0.,6.));
	float far=smoothstep(.45,1.1,length(px*vec2(100.,50.)));
	vec2 cell=floor(g);
	float h=h21(cell);
	float town=smoothstep(.08,.6,density*(.55+.9*ripple));
	float spot=smoothstep(.42,.05,length(fract(g)-vec2(h21(cell+3.),h21(cell+9.))*.5-.25))*step(1.-town*.8,h);
	vec2 st=abs(fract(g*.31)-.5);
	float street=(smoothstep(.06,.0,st.x)+smoothstep(.06,.0,st.y))*town*town;
	float near_=spot*(.5+3.*h21(cell+5.)*h21(cell+5.))+street*.35;
	float lit=mix(near_,town*town*.55,far);
	return mix(vec3(3.6,1.75,.55),vec3(2.4,2.6,2.7),step(.86,h21(floor(g*.12))))*lit;
}

vec2 noise_at(vec3 p,vec3 side,float scale){
	p*=scale;
	return texture(weather_map,p.zy).rg*side.x+texture(weather_map,p.xz).rg*side.y+texture(weather_map,p.xy).rg*side.z-.5;
}

vec3 surface(vec3 d,vec3 axis,float cosine,float z,vec3 sun){
	vec3 n=normalize(d*(cosine-z)-axis);
	vec3 globe=vec3(n.x,.63*n.y-.7766*n.z,.7766*n.y+.63*n.z);
	vec2 uv=globe_uv(globe)+vec2(longitude,0.);
	// Break the map's soft coastlines and fields into finer inlets, hills and farmland.
	// Read off three planes turned with the globe: by latitude and longitude it combs into streaks.
	float turn=longitude*tau;
	vec3 ground_at=vec3(globe.x*cos(turn)+globe.z*sin(turn),globe.y,globe.z*cos(turn)-globe.x*sin(turn));
	vec3 side=pow(abs(ground_at),vec3(6.));
	side/=side.x+side.y+side.z;
	vec2 fine=noise_at(ground_at,side,15.3);
	vec2 grain=noise_at(ground_at,side,65.);
	vec2 warp=fine*.0013+grain*.00035;
	// Packed channels hold storm density, sea coverage and settlement lights.
	vec3 terrain=texture(earth,uv+warp).rgb;
	vec3 mask=texture(layers,uv+warp).rgb;
	float sea=mask.g;
	float incidence=dot(n,normalize(vec3(-.66,.59,.46)))-eclipse*1.27;
	float day=smoothstep(-.17,.39,incidence);
	float dusk=exp(-abs(incidence)*14.)*(1.-eclipse*.91);
	float horizon=pow(max(0.,1.-z),3.);
	vec2 cloud_uv=uv+vec2(longitude*.017,.0016);
	vec2 eddy=texture(weather_map,uv*vec2(25.,14.)).rg;
	cloud_uv+=vec2(eddy.x-.5,eddy.y-.5)*.0009;
	float cloud=texture(layers,cloud_uv).r;
	float shadow=texture(layers,cloud_uv+vec2(-.0012,-.0021)).r;
	float wisps=texture(weather_map,cloud_uv*vec2(39.,18.)).r;
	cloud=smoothstep(.045,.88,cloud+.19*(wisps-.5)*smoothstep(.02,.24,cloud));
	float light=clamp(.76+1.15*(cloud-shadow)+.9*(wisps-.5),.25,1.23);
	// A stretched sun path on the water breaks into smaller wave facets.
	float glint=max(0.,dot(reflect(d,n),sun));
	float ripple=texture(weather_map,uv*vec2(74.,155.)).r;
	vec3 water=vec3(.004,.026,.086)+vec3(.006,.076,.148)*wisps;
	float peaks=1.-abs(2.*ripple-1.);
	// From orbit land is muted olive, umber and tan under blue air.
	float land=1.-sea;
	vec3 soil=mix(vec3(dot(terrain,vec3(.3,.5,.2))),terrain,.62)*mix(vec3(.72,.8,.58),vec3(1.18,.96,.74),smoothstep(-.22,.22,fine.x+grain.y*.7));
	soil*=.72+.9*(grain.x+.5)*(.6+.8*peaks);
	vec3 ground=mix(terrain*.55,soil,land)*(1.02+.3*(wisps-.5))+water*sea;
	ground+=vec3(.004,.019,.052)+vec3(.009,.028,.037)*pow(peaks,5.)*(1.-sea);
	ground+=sea*vec3(.001,.014,.029)*ripple;
	ground+=sea*vec3(1.,.82,.52)*(.24*pow(glint,28.)+pow(glint,260.)*ripple*3.);
	ground*=1.-.62*shadow;
	vec3 vapour=mix(vec3(.35,.58,.87),vec3(1.26,1.26,1.22),light*.8);
	vec3 col=mix(ground,vapour,cloud)*(.014+day);
	col+=vec3(.008,.032,.102)*(1.-day)*(.33+cloud);
	col+=vec3(1.25,.38,.09)*dusk*(.16+.53*cloud);
	float city=textureLod(layers,uv+warp,2.5).b*land;
	vec2 px=fwidth(uv);
	if(city*(1.-day)>.01) col+=(settlements(uv,city,ripple,warp,px)+vec3(1.,.42,.1)*city*city*.1)*(1.-day)*(1.-cloud*.87);
	// Long sight lines through the atmosphere shift the ground towards blue.
	col=mix(col,vec3(.036,.26,.72)*(.12+.88*day),horizon*.73);
	return col;
}

// A distant sunlit crescent, with the same regolith as the lunar course.
vec3 moon(vec3 background,vec3 ray,vec3 sun){
	vec3 center=normalize(vec3(.42,.305,-1.));
	float t=dot(ray,center);
	float radius=.069;
	float disc=t*t+radius*radius-1.;
	if(t>.99 && disc>0.){
		vec3 n=normalize(ray*(t-sqrt(disc))-center);
		vec2 uv=globe_uv(n);
		float basins=texture(moon_rock,uv*vec2(3.,1.5)).r;
		float maria=smoothstep(.36,.61,texture(weather_map,uv*.97).r);
		float dust=clamp(basins*8.-.24,.23,1.1)*(.64+.36*maria);
		float sunlit=smoothstep(-.03,.06,dot(n,sun));
		vec3 colour=vec3(.008,.014,.024)+sunlit*vec3(1.52,1.37,1.19)*pow(max(0.,dot(n,sun)),.54);
		return mix(background,dust*colour,smoothstep(0.,.00019,disc));
	}
	return background;
}

// The aurora as crews see it: thin folded sheets standing 100 to 300 km over the poles, green at the
// foot and red at the crown, lying across the night side and rising over the limb. Marched as shells;
// the pattern is fixed to the direction from the Earth's centre, so the rays stand upright.
// jit moves the shells by up to one step per pixel and frame: fixed shells print as a grid of dots.
vec3 aurora(vec3 d,vec3 axis,float cosine,float limb,float jit){
	const int STEPS=14;
	vec3 sum=vec3(0.);
	for(int i=0;i<STEPS;i++){
		float f=(float(i)+jit)/float(STEPS);
		float r=.8853*(1.+mix(.014,.05,f));
		float inside=r*r-1.+cosine*cosine;
		if(inside<=0.) continue;
		float reach=sqrt(inside);
		vec3 tint=vec3(.05,1.,.42)*exp(-f*4.2)*smoothstep(0.,.1,f)+vec3(.95,.07,.16)*.16*smoothstep(.25,.6,f)*(1.-smoothstep(.75,1.,f));
		for(int side=0;side<2;side++){
			if(side==1 && limb>0.) break; // the far sheet is behind the Earth
			vec3 n=normalize(d*(cosine+(side==0?-reach:reach))-axis);
			vec2 uv=vec2(n.x,n.y*.6-n.z*.8)+vec2(longitude*3.,0.);
			float broad=texture(weather_map,uv*.55+vec2(.13,.4)).r;
			float bend=broad+.22*(texture(weather_map,uv*2.1).g-.5);
			// Two level lines of a slow field make the long folded ribbons.
			float w=mix(62.,36.,f);
			float a=(bend-.47)*w;
			float b=(bend-.60)*w*1.5;
			float ribbon=exp(-a*a)+.55*exp(-b*b);
			float rays=.35+1.3*smoothstep(.35,.75,texture(weather_map,uv*17.).r);
			float slant=min(1./max(.18,abs(dot(d,n))),4.);
			// Daylight drowns it: only the side turned from the sun shows any.
			float night=smoothstep(-.12,-.42,dot(n,normalize(vec3(-.66,.59,.46)))-eclipse*1.27);
			sum+=tint*ribbon*rays*slant*night;
		}
	}
	return sum*(2.3/float(STEPS));
}

void sky(){
	vec3 d=EYEDIR;
	vec3 sun=normalize(vec3(-.46,.19,-.87));
	float glare=max(0.,dot(d,sun));
	vec3 air=mix(vec3(1.3,.54,.29),vec3(.048,.21,.58),smoothstep(-.055,.29,d.y));
	vec2 clouds_uv=d.xz*.15/max(d.y+.05,.04);
	float haze=texture(weather_map,clouds_uv).r;
	// Thin high cloud above the decks; it clears early in the climb.
	air+=vec3(1.,.64,.51)*smoothstep(.5,.9,haze)*smoothstep(.0,.12,d.y)*(1.-smoothstep(.1,.45,ascent));
	air+=vec3(1.,.51,.22)*pow(glare,13.)*1.3;
	vec3 space=vec3(.0009,.002,.009)+starfield(d);
	space=moon(space,d,sun);
	vec3 axis=normalize(vec3(tilt,-.84,-.55));
	float cosine=dot(d,axis);
	float limb=cosine-.465;
	float altitude=abs(limb);
	if(limb>0. && ascent>0.){
		float z=sqrt(max(0.,cosine*cosine-.465*.465));
		space=surface(d,axis,cosine,z,sun);
	}
	float sunset=pow(glare,6.)*(1.-eclipse);
	vec3 rim=mix(vec3(.085,.59,1.56),vec3(2.5,.74,.24),sunset);
	space+=vec3(.025,.145,.58)*exp(-altitude*19.);
	space+=rim*exp(-altitude*68.)+vec3(.63,1.14,1.68)*exp(-altitude*260.);
	space+=vec3(1.,.26,.05)*exp(-abs(limb+.014)*330.)*(sunset+.2*eclipse);
	if(eclipse>.001 && ascent>.5 && !AT_CUBEMAP_PASS) space+=aurora(d,axis,cosine,limb,fract(52.9829189*fract(dot(FRAGCOORD.xy+5.588238*mod(floor(TIME*60.),64.),vec2(.06711056,.00583715)))))*smoothstep(.35,.9,eclipse);
	// The zenith turns indigo first. The warm horizon lingers below the car.
 float high=smoothstep(.1,.96,d.y);
 float vacuum=smoothstep(.12,.98,ascent+.17*high*(1.-ascent));
 vec3 sky_tint=mix(air,vec3(.008,.046,.20),smoothstep(.08,.76,ascent)*(.65+.35*high));
 float limb_haze=exp(-abs(d.y+.12)*6.)*sin(ascent*3.14159);
 vec3 col=mix(sky_tint,space,vacuum)+vec3(.22,.62,1.34)*limb_haze;
	float visible=1.-ascent*smoothstep(-.009,.009,limb);
	col+=(1.-eclipse)*visible*vec3(1.,.84,.63)*(pow(glare,720.)*1.6+smoothstep(.99966,.9998,glare)*14.);
	COLOR=col;
}
