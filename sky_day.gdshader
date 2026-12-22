shader_type sky;
// Daylight sky for the Preserve: Rayleigh gradient, sun disc, lit cumulus and
// hazed far ranges. Driven by the directional light; the animated megastructure layers
// (TIME, launch) are skipped in the cubemap pass so radiance stays stable.
uniform float haze = .5;   // 1 dawn mist, 0 crisp alpine air
uniform float cover = .45; // cumulus coverage
uniform float peaks = 1.;  // far mountain silhouettes
uniform float bright = 1.;
uniform float glow = 1.;  // low-sun warmth on the horizon; the forest keeps it cool
uniform float launch = -1.; // seconds since the far rocket lit, <0 none (preserve.gd)
uniform float pad = 0.;     // which of the two pads it left from
// Set each frame by preserve.gd from the 3D ground station and pad, so the painted tether and
// the first launch's plume rise out of the real geometry wherever the camera is.
uniform float elev_az = .21;           // tether bearing
uniform vec2 pad_dir = vec2(-.5, .032); // bearing and elevation of the 3D launch mount
uniform bool port3d = false;           // the near pad is real geometry: skip its painted tower
// Beyond the reserve: orbital ring, space elevator, spaceport, arcologies and
// satellite trains. Angles in radians; az is bearing right of -Z like preserve.gd.
const float PX = .0012;
const vec3 RING_N = vec3(0., .922, .387); // ring arc peaks ~23 deg straight ahead
const float PORT_AZ = -.50;  // spaceport bearing
float line(float x, float w){ return 1.-smoothstep(w, w+PX, abs(x)); }
float spot(vec2 p, float r){ return 1.-smoothstep(r, r+PX, length(p)); }
float hash(vec2 p){ vec3 q=fract(p.xyx*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float noise(vec2 p){vec2 i=floor(p),u=fract(p);u=u*u*(3.-2.*u);return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);}
float fbm(vec2 p){float v=0.,a=.5;for(int i=0;i<5;i++){v+=a*noise(p);p=p*2.03+vec2(17.3,9.1);a*=.5;}return v;}
// Ridged noise worn into crests and valleys, rising from nothing at the near foot of the range.
float alps(vec2 p,int octaves){
 float rise=smoothstep(.78,1.25,length(p)), v=0., a=.5, w=1.;
 p=p*4.5+vec2(31.,17.);
 for(int i=0;i<octaves;i++){
  float r=1.-abs(2.*noise(p)-1.);
  r*=r*w;v+=a*r;w=clamp(r*1.5+.2,0.,1.);a*=.46;
  p=mat2(vec2(1.62,-1.2),vec2(1.2,1.62))*p+vec2(5.3,9.1);
 }
 return rise*(.12+v);
}
void sky(){
 vec3 d=EYEDIR;
 vec3 l=normalize(LIGHT0_DIRECTION);
 float y=max(d.y,0.);
 float a=max(dot(d,l),0.);
 float low=(1.-smoothstep(.05,.5,l.y))*glow;
 vec3 zenith=mix(vec3(.045,.17,.58),vec3(.20,.34,.56),haze)*mix(1.,.8,low);
 vec3 horizon=mix(vec3(.50,.70,.98),vec3(.80,.85,.90),haze);
 horizon=mix(horizon,vec3(1.15,.80,.52),low*(.08+.67*pow(a,3.)));
 vec3 col=mix(horizon,zenith,1.-exp(-y*mix(4.6,2.4,haze)));
 vec3 warm=mix(vec3(1.),vec3(1.,.72,.45),low);
 col+=warm*(pow(a,5.)*.22*(.35+haze)+pow(a,40.)*.55);
 float az=atan(d.x,-d.z);
 float el=asin(clamp(d.y,-1.,1.));
 float ce=cos(el);
 // Aerial perspective for things on the far horizon.
 float far=.42+.38*haze;
 vec3 sl=vec3(1.05,1.,.94)*(.75+.5*pow(a,2.));
 if(!AT_CUBEMAP_PASS){
  // Orbital ring: a faint daylight band, sunlit stations every 6 degrees.
  float g=dot(d,RING_N);
  vec3 ru=normalize(cross(RING_N,vec3(1,0,0)));
  float phi=atan(dot(d,vec3(1,0,0)),dot(d,ru));
  float k=fract(phi/.1047+.5)-.5;
  // A girder seen from below: sunlit top flange, web, underside in its own shadow. Its bays and rails are finer than
  // a pixel from the ground and only fray the line, so they are left out.
  float up=g/.0036, soft=max(PX,fwidth(g)*1.3);
  float hull=1.-smoothstep(.0036-soft*.5,.0036+soft*.5,abs(g));
  float web=mix(.08,.42,smoothstep(-.7,.1,up))+.55*smoothstep(.1,.9,up);
  vec2 q=vec2(k*.1047,g+.0006);
  float stn=1.-smoothstep(0.,PX,length(max(abs(q)-vec2(.0055,.002),0.))-.0034);
  float drum=(.05+.95*smoothstep(-.0035,.0045,q.y));
  float ring=max(hull,stn)*smoothstep(0.,.08,d.y);
  vec3 steel=mix(horizon*.28,sl*1.2,clamp(mix(web,drum,stn),0.,1.));
  col=mix(col,mix(horizon,steel,.9),ring*mix(.95,.75,haze));
  // Space elevator: tether from beyond the ranges up to its station on the ring.
  float top=atan(RING_N.z*cos(elev_az),RING_N.y);
  float dx=(az-elev_az)*ce;
  if(el<top+.01){
   float u=clamp(el/top,0.,1.);
   float teth=line(dx,.0009+.003*pow(1.-u,6.))*(1.-step(top,el));
   vec3 tc=mix(horizon*.42,sl*1.2,smoothstep(.25,.8,u))+sl*.6*line(dx+.0004,.0002);
   col=mix(col,mix(tc,horizon,far*.6*(1.-u)),teth*.9);
   // Three climbers, two up one down, with red beacons.
   for(int i=0;i<3;i++){
    float f=fract(TIME*.012+float(i)*.37);
    float h=(i==1?1.-f:f)*top;
    float pod=spot(vec2(dx,(el-h)*.55),.0019);
    col=mix(col,sl*1.3,pod*.9);
    col+=vec3(2.4,.15,.08)*spot(vec2(dx,el-h-.0016),.0006)*step(.55,fract(TIME*.9+float(i)*.3));
   }
   for(int i=1;i<6;i++) col+=vec3(2.2,.12,.06)*spot(vec2(dx,el-top*float(i)/6.),.0006)*step(.8,fract(TIME*.6+float(i)*.21));
   col=mix(col,sl*1.3,spot(vec2(dx*.5,el-top),.006));
  }
  // Satellite trains at dawn and dusk.
  float dusk=(1.-smoothstep(.2,.7,l.y))*smoothstep(.12,.3,d.y);
  if(dusk>0.){
   for(int t=0;t<2;t++){
    float o=float(t)*1.9;
    vec3 sn=normalize(vec3(sin(o+.4),.35,cos(o+.4)));
    vec3 su=normalize(cross(sn,vec3(0,1,0)));
    vec3 sv=cross(sn,su);
    float sp=atan(dot(d,sv),dot(d,su))-TIME*.006-o;
    float idx=floor(sp/.011);
    float along=(fract(sp/.011)-.5)*.011;
    float on=step(-26.,mod(idx,180.)-180.)*spot(vec2(along,dot(d,sn)),.0008);
    float glint=.5+2.5*step(.93,hash(vec2(idx,floor(TIME*2.))));
    col+=vec3(1.,1.,1.1)*on*glint*dusk*.9;
   }
  }
 }
 vec2 p=d.xz/(y+.13)*1.45+vec2(3.1,7.7);
 float f=fbm(p);
 float m=smoothstep(1.42-cover,1.62-cover,f*1.9)*smoothstep(.015,.14,d.y);
 float lit=clamp(.5+2.6*(f-fbm(p+l.xz*.14)),0.,1.);
 vec3 cloud=mix(vec3(.50,.57,.70),vec3(1.32,1.27,1.18),lit)*(1.+.5*pow(a,4.));
 cloud=mix(cloud,cloud*vec3(1.2,.96,.78),low*.6);
 cloud=mix(cloud,horizon,exp(-y*6.5));
 col=mix(col,cloud,m*.94);
 col+=LIGHT0_COLOR*smoothstep(.99994,.99998,dot(d,l))*60.*(1.-m);
 // The plain toward the spaceport keeps the ranges low.
 float plain=1.-smoothstep(.06,.2,abs(az-PORT_AZ));
 // The far range is a height field, marched outward along the ground, its first crests at distance 1.
 // Nothing ends in a line: the foot is woods sinking into the haze.
 float tall=peaks*.135*(1.-.82*plain), t=d.y/max(length(d.xz),.001);
 if(t>-.01&&t<tall*.95){
  vec2 b=normalize(d.xz);
  int steps=AT_CUBEMAP_PASS?12:26;
  float r=.78, last=.78, miss=-1.;
  bool hit=false;
  for(int i=1;i<=steps;i++){
   float at=.78+float(i)/float(steps), over=tall*alps(b*at,4)/at-t;
   if(over>miss){miss=over;r=at;}
   if(over>0.){hit=true;break;}
   last=at;
  }
  if(hit) for(int i=0;i<4;i++){
   float mid=(last+r)*.5;
   if(tall*alps(b*mid,4)>t*mid) r=mid; else last=mid;
  }
  float cov=hit?1.:smoothstep(-.0012,0.,miss);
  if(cov>0.){
   vec2 q=b*r;
   const float e=.004;
   float h=alps(q,6);
   vec2 g=vec2(alps(q+vec2(e,0.),6)-h,alps(q+vec2(0.,e),6)-h)*(.135/e);
   float lit=max(dot(normalize(vec3(-g.x,1.,-g.y)),l),0.), rough=noise(q*110.)-.5, grit=noise(q*260.)-.5;
   // Snow lies where it can: not on the steepest faces, not below the snowline. Woods take the feet.
   float cap=smoothstep(.2,.34,h+.16*rough+.06*grit)*(1.-.92*smoothstep(.66,1.,length(g)+.5*rough+.35*grit));
   vec3 c=mix(vec3(.17,.18,.21),vec3(.05,.09,.07),smoothstep(.27,.17,h+.1*rough));
   c=mix(c,vec3(.82,.86,.92),cap)*(vec3(.16,.23,.36)+1.05*warm*lit);
   float clear=(.84-.4*haze)*(1.-.62*exp(-max(t,0.)/.016))*exp(-(r-1.)*.5);
   col=mix(col,mix(horizon,c,min(clear,1.)),cov);
  }
 }
 // Megastructures stand in front of the far range and behind the near one.
 if(!AT_CUBEMAP_PASS){
  // Arcologies: slender half-mirrored towers far beyond the boundary.
  for(int i=0;i<7;i++){
   float fi=float(i);
   float ta=(i<5?.34+fi*.055:-.2-(fi-5.)*.06)+.01*sin(fi*7.);
   float th=(i<5?.1+.1*hash(vec2(fi,3.)):.08+.015*(fi-5.));
   float tw=.0035+.0025*hash(vec2(fi,9.));
   float tx=(az-ta)*ce;
   float w=tw*(1.-.55*el/th)+.0003;
   float body=line(tx,w)*(1.-smoothstep(th-PX,th,el))*step(-.01,el);
   float spire=line(tx,.0003)*step(th,el)*(1.-step(th+.012,el));
   float upper=smoothstep(.45*th,.5*th,el);
   vec3 mirror=mix(horizon*1.05,zenith*1.6,.35)+warm*pow(a,8.)*(.5+.5*sign(tx*l.x+.0001));
   vec3 tc=mix(horizon*.42,mirror,upper);
   tc+=vec3(.9,.95,1.)*.25*line(fract(el*180.)-.5,.06)*(1.-upper);
   float hz=far*.75+(i<5?0.:.1);
   col=mix(col,mix(tc,horizon,hz),max(body,spire*.7));
   col+=vec3(2.,.1,.05)*spot(vec2(tx,el-th-.012),.0007)*step(.5,fract(TIME*.5+fi*.17));
  }
  // Spaceport on a far coastal plateau: two launch towers with catch arms and steel ships.
  float base=.022;
  float shelf=1.-smoothstep(.1,.16,abs(az-PORT_AZ-.02));
  col=mix(col,mix(horizon*.62,horizon,far),shelf*(1.-smoothstep(base-PX,base,el+.0015*sin(az*90.))));
  for(int i=0;i<2;i++){
   if(i==0&&port3d) continue;
   float px=(az-PORT_AZ-float(i)*.045)*ce;
   vec3 dark=mix(horizon*.38,horizon,far*.8);
   float tower=line(px,.0022)*step(base-.004,el)*(1.-step(base+.065,el));
   float arm=line(px-.0055,.0042)*line(el-base-.048,.001);
   col=mix(col,dark,max(tower,arm));
   float has=(float(i)==pad&&launch>=0.)?0.:1.;
   float ship=line(px-.0072,.0021)*step(base-.004,el)*(1.-smoothstep(base+.052,base+.06,el))*has;
   vec3 steel=mix(horizon*1.1,sl*1.6,.5+.5*pow(a,3.))+sl*.5*line(px-.0064,.0005);
   col=mix(col,mix(steel,horizon,far*.55),ship);
   col+=vec3(2.,.12,.06)*spot(vec2(px,el-base-.068),.0011)*step(.5,fract(TIME*.7+float(i)*.5));
  }
  // Launch: plume climbing on a long arc toward the ring, contrail left behind.
  if(launch>=0.){
   float H=.5, K=.42, T=40., lb=base+.01, PO=PORT_AZ+pad*.045+.007, veil=1.-.85*m;
   if(pad<.5&&port3d){ PO=pad_dir.x; lb=pad_dir.y; }
   float uh=pow(clamp(launch/T,0.,1.),.8);
   float u=(el-lb)/H;
   if(u>-.05&&u<uh+.03){
    float uu=clamp(u,0.,uh);
    float x=(az-(PO+K*uu*uu))*ce;
    float age=launch-T*pow(max(uu,1e-4),1.25);
    float dd=abs(x)/sqrt(1.+pow(2.*K*uu*ce/H,2.));
    float wid=.0018+.0003*age+.014*exp(-uu*18.);
    float trail=exp(-pow(dd/wid,2.)*1.5)*(.6+.4*noise(vec2(uu*90.,age*.3)))*step(0.,u)*exp(-age/100.);
    col=mix(col,mix(sl*1.2,horizon,.2),min(trail,1.)*.9*veil);
   }
   vec2 head=vec2(PO+K*uh*uh,lb+H*uh);
   vec2 q=vec2((az-head.x)*ce,el-head.y);
   float burn=1.-smoothstep(T,T+3.,launch);
   float r=length(q);
   col+=vec3(1.,.8,.55)*burn*veil*(spot(q,.002)*16.+exp(-r/.008)*2.5+exp(-r/.04)*.35);
  }
 }
 col=mix(col,horizon*.62,smoothstep(0.,-.06,d.y));
 COLOR=col*bright;
}
