shader_type sky;
#include "res://starfield.gdshaderinc"
uniform sampler2D earth : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D layers : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detail : filter_linear_mipmap, repeat_enable; // R relief, G cloud heads, B mottle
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

vec3 surface(vec3 d,vec3 axis,float cosine,float z,vec3 sun){
	vec3 n=normalize(d*(cosine-z)-axis);
	vec3 globe=vec3(n.x,.63*n.y-.7766*n.z,.7766*n.y+.63*n.z);
	vec2 uv=globe_uv(globe)+vec2(longitude,0.);
	// The maps cover 56 W to 200 E and 38 N to 26 S (tools/orbit_earth.py); the detail tile repeats every 9 degrees.
	vec2 at=vec2(uv.x*360.-124.,uv.y*180.-52.)/vec2(256.,64.);
	vec2 near_uv=uv*vec2(360.,180.)/9.;
	vec3 fine=texture(detail,near_uv).rgb;
	vec3 terrain=texture(earth,at).rgb;
	vec3 mask=texture(layers,at).rgb;
	// The sea channel also tells mountains (0) from plains (.4) on land.
	float sea=smoothstep(.45,.8,mask.g);
	float rugged=1.-clamp(mask.g*2.5,0.,1.);
	float incidence=dot(n,normalize(vec3(-.66,.59,.46)))-eclipse*1.27;
	float day=smoothstep(-.17,.39,incidence);
	float dusk=exp(-abs(incidence)*14.)*(1.-eclipse*.91);
	float mu=max(.015,-dot(n,d));
	// Weather drifts slowly over the ground. The sun stands in the south-west, so a second look that way
	// gives both the lit flank of a cloud and the shadow it drops.
	vec2 cloud_at=at+vec2(longitude*.024,0.);
	vec2 px=fwidth(uv);
	float level=log2(max(1.,max(px.x*11520.,px.y*5760.)));
	float cover=textureLod(layers,cloud_at,level).r;
	float toward=textureLod(layers,cloud_at+vec2(-.0009,.0011),level).r;
	vec2 heads_at=near_uv*1.37+vec2(.31,.17)+(fine.rb-.5)*.05;
	float billow=texture(detail,heads_at).g;
	float shaded=texture(detail,heads_at+vec2(-.011,.014)).g;
	// A finer copy frays the round heads, or they print as flecks of paint.
	float heads=billow*.62+texture(detail,near_uv*5.1+.37).g*.38;
	// Mostly the soft mass of the weather round about, so lone puffs fade and decks hold together; the tile then
	// thins and thickens it, and edges go through veils instead of stopping dead.
	float mass=cover*.25+textureLod(layers,cloud_at,max(2.,level)).r*.40+textureLod(layers,cloud_at,max(4.,level)).r*.50;
	float cloud=smoothstep(.16,1.05,mass*(.40+1.2*heads));
	// High thick tops are brightest; thin and shaded cloud is grey-blue.
	float light=clamp(.10+.52*mass+1.3*(cover-toward)+.9*(heads-.5)+1.5*(billow-shaded),.04,1.);
	// A stretched sun path on the water breaks into smaller wave facets.
	float glint=max(0.,dot(reflect(d,n),sun));
	float ripple=texture(weather_map,uv*vec2(74.,155.)).r;
	float land=1.-sea;
	vec3 ground=terrain*(1.+land*((fine.r-.5)*mix(.38,1.5,rugged)+(fine.b-.5)*.7));
	ground+=sea*(vec3(.002,.018,.056)+vec3(0.,.012,.026)*ripple);
	ground+=sea*vec3(1.,.82,.52)*(.24*pow(glint,28.)+pow(glint,260.)*ripple*3.);
	ground*=1.-.6*toward*(1.-cloud);
	vec3 vapour=mix(vec3(.17,.26,.42),vec3(.95,.93,.89),light);
	vec3 col=mix(ground,vapour,cloud)*(.014+day);
	col+=vec3(.008,.032,.102)*(1.-day)*(.33+cloud);
	col+=vec3(1.25,.38,.09)*dusk*(.16+.53*cloud);
	float city=textureLod(layers,at,2.).b*land;
	if(city*(1.-day)>.01) col+=(settlements(uv,city,ripple,(fine.rb-.5)*.0013,px)+vec3(1.,.42,.1)*city*city*.1)*(1.-day)*(1.-cloud*.87);
	// Air: a thin blue veil straight down that thickens and pales along the sight line to the limb.
	float air=1.-exp(-.075/mu);
	col=mix(col,mix(vec3(.045,.20,.52),vec3(.13,.40,.86),air)*(.10+.90*day),air*.92);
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
			// Along a slanted sight line neighbouring shells part: wider, fainter ribbons there run together.
			float upright=abs(dot(d,n));
			float thin=clamp(upright*1.1,.25,1.);
			vec2 uv=vec2(n.x,n.y*.6-n.z*.8)+vec2(longitude*3.,0.);
			float broad=textureLod(weather_map,uv*.55+vec2(.13,.4),0.).r;
			float bend=broad+.22*(textureLod(weather_map,uv*2.1,1.).g-.5);
			// Two level lines of a slow field make the long folded ribbons.
			float w=mix(62.,36.,f)*thin;
			float a=(bend-.47)*w;
			float b=(bend-.60)*w*1.5;
			float ribbon=exp(-a*a)+.55*exp(-b*b);
			float rays=.35+1.3*smoothstep(.35,.75,textureLod(weather_map,uv*17.,mix(4.,1.,thin)).r);
			float slant=min(1./max(.18,upright),4.);
			// Daylight drowns it: only the side turned from the sun shows any.
			float night=smoothstep(-.12,-.42,dot(n,normalize(vec3(-.66,.59,.46)))-eclipse*1.27);
			sum+=tint*ribbon*rays*slant*night*sqrt(thin);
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
	vec3 space=vec3(.0009,.002,.009)+starfield(d)*smoothstep(.45,1.,ascent);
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
	if(eclipse>.001 && ascent>.5 && !AT_CUBEMAP_PASS) space+=aurora(d,axis,cosine,limb,h21(FRAGCOORD.xy*.37+mod(floor(TIME*60.),64.)*vec2(7.13,3.71)))*smoothstep(.35,.9,eclipse);
	// The zenith turns indigo first. The warm horizon lingers below the car.
	float high=smoothstep(.1,.96,d.y);
	float vacuum=smoothstep(.12,.98,ascent+(.12+.4*smoothstep(.1,.45,ascent))*high*(1.-ascent));
	vec3 sky_tint=mix(air,vec3(.008,.046,.20),smoothstep(.08,.76,ascent)*(.65+.35*high));
	float limb_haze=exp(-abs(d.y+.12)*6.)*sin(ascent*3.14159);
	vec3 col=mix(sky_tint,space,vacuum)+vec3(.22,.62,1.34)*limb_haze;
	float visible=1.-ascent*smoothstep(-.009,.009,limb);
	col+=(1.-eclipse)*visible*vec3(1.,.84,.63)*(pow(glare,720.)*1.6+smoothstep(.99966,.9998,glare)*14.);
	COLOR=col;
}
