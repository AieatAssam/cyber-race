shader_type sky;
uniform sampler2D stars : source_color, filter_linear_mipmap;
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

vec3 surface(vec3 d,vec3 axis,float cosine,float z,vec3 sun){
	vec3 n=normalize(d*(cosine-z)-axis);
	vec3 globe=vec3(n.x,.63*n.y-.7766*n.z,.7766*n.y+.63*n.z);
	vec2 uv=globe_uv(globe)+vec2(longitude,0.);
	// Packed channels hold storm density, sea coverage and settlement lights.
	vec3 terrain=texture(earth,uv).rgb;
	vec3 mask=texture(layers,uv).rgb;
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
	vec3 ground=terrain*(1.02+.5*peaks+.36*(wisps-.5))+water*sea;
	ground+=vec3(.004,.019,.052)+vec3(.009,.028,.037)*pow(peaks,5.)*(1.-sea);
	ground+=sea*vec3(.001,.014,.029)*ripple;
	ground+=sea*vec3(1.,.82,.52)*(.24*pow(glint,28.)+pow(glint,260.)*ripple*3.);
	ground*=1.-.62*shadow;
	vec3 vapour=mix(vec3(.35,.58,.87),vec3(1.26,1.26,1.22),light*.8);
	vec3 col=mix(ground,vapour,cloud)*(.014+day);
	col+=vec3(.008,.032,.102)*(1.-day)*(.33+cloud);
	col+=vec3(1.25,.38,.09)*dusk*(.16+.53*cloud);
	float city=textureLod(layers,uv,2.5).b;
	float lights=mask.b*(.09+smoothstep(.58,.82,ripple)*3.)+city*.12;
	col+=vec3(3.7,1.39,.25)*lights*(1.-day)*(1.-cloud*.87);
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
		vec3 colour=vec3(.026,.055,.109)+sunlit*vec3(1.52,1.37,1.19)*pow(max(0.,dot(n,sun)),.54);
		return mix(background,dust*colour,smoothstep(0.,.00019,disc));
	}
	return background;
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
	vec3 space=vec3(.0009,.002,.009)+texture(stars,globe_uv(d)).rgb*1.85;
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
	if(eclipse>.001 && limb<.08){
		float angle=atan(d.x,-d.z);
		float w=angle*.7+longitude*3.;
		float arc=limb+.036+.023*sin(14.*w)+.009*sin(43.*w);
		float fold=texture(weather_map,vec2(w,.44)).r;
		float ray=texture(weather_map,vec2(w*3.+arc*.13,.18)).r;
		float density=smoothstep(.19,.72,fold)*(.3+ray*1.4);
		vec3 hue=mix(vec3(.035,1.53,.86),vec3(.32,.086,1.),smoothstep(.0,.13,-arc));
		space+=hue*density*eclipse*exp(-abs(arc)*(arc>0.?81.:15.));
	}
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
