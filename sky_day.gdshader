shader_type sky;
// Daylight sky for the Preserve: Rayleigh gradient, sun disc, lit cumulus and
// hazed far ranges. Driven by the directional light; no TIME so radiance is stable.
uniform float haze = .5;   // 1 dawn mist, 0 crisp alpine air
uniform float cover = .45; // cumulus coverage
uniform float peaks = 1.;  // far mountain silhouettes
uniform float bright = 1.;
uniform float glow = 1.;  // low-sun warmth on the horizon; the forest keeps it cool
float hash(vec2 p){ vec3 q=fract(p.xyx*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float noise(vec2 p){vec2 i=floor(p),u=fract(p);u=u*u*(3.-2.*u);return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);}
float fbm(vec2 p){float v=0.,a=.5;for(int i=0;i<5;i++){v+=a*noise(p);p=p*2.03+vec2(17.3,9.1);a*=.5;}return v;}
void sky(){
 vec3 d=EYEDIR;
 vec3 l=normalize(LIGHT0_DIRECTION);
 float y=max(d.y,0.);
 float a=max(dot(d,l),0.);
 float low=(1.-smoothstep(.05,.5,l.y))*glow;
 vec3 zenith=mix(vec3(.045,.17,.58),vec3(.20,.34,.56),haze)*mix(1.,.8,low);
 vec3 horizon=mix(vec3(.50,.70,.98),vec3(.80,.85,.90),haze);
 horizon=mix(horizon,vec3(1.15,.80,.52),low*(.35+.4*pow(a,2.)));
 vec3 col=mix(horizon,zenith,1.-exp(-y*mix(4.6,2.4,haze)));
 vec3 warm=mix(vec3(1.),vec3(1.,.72,.45),low);
 col+=warm*(pow(a,5.)*.22*(.35+haze)+pow(a,40.)*.55);
 vec2 p=d.xz/(y+.13)*1.45+vec2(3.1,7.7);
 float f=fbm(p);
 float m=smoothstep(1.4-cover,1.68-cover,f*1.9)*smoothstep(.015,.14,d.y);
 float lit=clamp(.5+2.6*(f-fbm(p+l.xz*.14)),0.,1.);
 vec3 cloud=mix(vec3(.50,.57,.70),vec3(1.32,1.27,1.18),lit)*(1.+.5*pow(a,4.));
 cloud=mix(cloud,cloud*vec3(1.25,.92,.7),low*.7);
 cloud=mix(cloud,horizon,exp(-y*6.5));
 col=mix(col,cloud,m*.94);
 col+=LIGHT0_COLOR*smoothstep(.99994,.99998,dot(d,l))*60.*(1.-m);
 // Two hazed ranges with snow caps on the far one.
 float az=atan(d.x,-d.z);
 float r1=peaks*(.018+.11*fbm(vec2(az*2.6+11.,2.)));
 float r2=peaks*(.012+.06*fbm(vec2(az*4.4+3.,7.)));
 vec3 rock=mix(vec3(.30,.39,.55),horizon,.42+.4*haze);
 vec3 snow=mix(vec3(.95,.97,1.02),horizon,.25+.4*haze);
 float cap=smoothstep(.6*r1,.95*r1,d.y+.012*noise(vec2(az*60.,1.)));
 col=mix(col,mix(rock,snow,cap),1.-smoothstep(r1-.0015,r1+.0015,d.y));
 col=mix(col,mix(rock*.82,horizon,.2+.45*haze),1.-smoothstep(r2-.0015,r2+.0015,d.y));
 col=mix(col,horizon*.62,smoothstep(0.,-.06,d.y));
 COLOR=col*bright;
}
