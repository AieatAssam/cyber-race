shader_type sky;
// HEKLA DEEP sky: polar night. Stars, a moving aurora (vertical curtains extruded from
// drifting warped bands, sampled at several heights along the ray), eroded ranges baked by
// tools/hekla_surfaces.py, and below
// the horizon a snow plain or cloud sea found by a ray-plane hit from the real camera
// position, so the particle-collider ring painted on it keeps true perspective and parallax.
#include "res://starfield.gdshaderinc"
#include "res://hekla_cloud.gdshaderinc"
uniform vec3 cam=vec3(0.,120.,0.);
uniform float plain_y=112.;
uniform vec2 ring_c=vec2(1400.,-5200.);
uniform float ring_r=2500.;
uniform float cloud=0.;   // 0 snow plain (tundra), 1 cloud sea (summit)
uniform float power=1.;   // aurora strength
uniform sampler2D range_map:repeat_disable,filter_linear_mipmap; // R moonlit, G snow, B haze, A coverage
uniform vec2 face_dir=vec2(0.,1.); // from the peak towards the road: the lava runs on this side
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
float fbm(vec2 p){return vn(p)*.55+vn(p*2.1+3.7)*.3+vn(p*4.3+9.1)*.15;}
float curtain(vec2 p,float t){
 float w=vn(p*.33+vec2(t*.021,0.))*3.2+vn(p*1.07-vec2(0.,t*.034))*.9;
 float y=p.y+w;
 float band=abs(fract(y*.26)-.5);
 float d=smoothstep(.085,.0,band)+.25*smoothstep(.22,.0,band);
 float rays=.35+.65*vn(vec2(p.x*11.+w*5.,t*.3+y));
 float patch=smoothstep(.3,.62,vn(p*.11+vec2(t*.006,3.)));
 return d*rays*patch;
}
// The neighbour in eruption: a real cone standing in the cloud sea at `peak`, found by marching the ray
// from the true camera position, so it turns, grows and slides behind the road as a mountain does.
const float FOOT=3000.;
const float RIM=210.;
const float TOP=880.;
const vec3 MOON=vec3(.62,.55,.56);
float vn3(vec3 p){
 vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 vec2 a=i.xy+i.z*vec2(37.,17.),b=a+vec2(37.,17.);
 return mix(mix(mix(h21(a),h21(a+vec2(1,0)),f.x),mix(h21(a+vec2(0,1)),h21(a+vec2(1,1)),f.x),f.y),
            mix(mix(h21(b),h21(b+vec2(1,0)),f.x),mix(h21(b+vec2(0,1)),h21(b+vec2(1,1)),f.x),f.y),f.z);
}
// Height of the flank above the clouds. Ridges run down from the rim because the noise is read by bearing.
float flank(vec2 p){
 float r=length(p);
 vec2 u=p/max(r,1.);
 float s=clamp(1.-(r-RIM)/(FOOT-RIM),0.,1.);
 float h=TOP*pow(s,2.1)-130.*(1.-smoothstep(RIM*.35,RIM,r));
 float open=smoothstep(0.,.35,1.-s);
 float ribs=1.-abs(2.*vn(u*6.+3.)-1.)+.55*(1.-abs(2.*vn(u*17.+r*.0011)-1.));
 h+=(ribs-.8)*(30.+150.*open)*s+(vn(p*.011)-.5)*60.*s+(vn(p*.034)-.5)*22.*s;
 return h+(vn(u*4.+9.)-.5)*70.*smoothstep(.75,1.,s);
}
// Never below flank(): lets the march step through open air without reading any noise.
float over(vec2 p){
 float s=clamp(1.-(length(p)-RIM)/(FOOT-RIM),0.,1.);
 return TOP*pow(s,2.1)+176.*s+35.*smoothstep(.75,1.,s);
}
vec3 volcano(vec3 col,vec3 d,float jit,float t,float far){
 vec3 o=cam-peak;
 // The mountain: march the ray through the cylinder that holds it, down to the cloud tops.
 float a=dot(d.xz,d.xz),b=dot(o.xz,d.xz),c=dot(o.xz,o.xz)-FOOT*FOOT;
 float q=b*b-a*c;
 float hit=-1.;
 if(q>0.){
  float t0=max((-b-sqrt(q))/a,0.),t1=(-b+sqrt(q))/a;
  if(d.y<0.) t1=min(t1,o.y/-d.y);
  if(d.y>.0001) t1=min(t1,(TOP+90.-o.y)/d.y);
  const int N=44;
  float dt=(t1-t0)/float(N);
  if(dt>0.) for(int i=1;i<=N;i++){
   vec3 p=o+d*(t0+dt*float(i));
   if(p.y<over(p.xz) && p.y<flank(p.xz)){
    float lo=t0+dt*float(i-1),hi=lo+dt;
    for(int k=0;k<6;k++){
     float m=.5*(lo+hi);
     vec3 v=o+d*m;
     if(v.y<flank(v.xz)) hi=m; else lo=m;
    }
    hit=hi;
    break;
   }
  }
 }
 vec3 moon=normalize(MOON);
 if(hit>0.){
  vec3 p=o+d*hit;
  float e=max(9.,hit*.0022);
  float h0=flank(p.xz);
  vec3 n=normalize(vec3(h0-flank(p.xz+vec2(e,0.)),e,h0-flank(p.xz+vec2(0.,e))));
  float r=length(p.xz);
  // Snow lies in the hollows and on the gentler slopes; fresh ash has blackened the lee side and the summit.
  float grit=vn(p.xz*.05)*.6+vn(p.xz*.013+5.)*.4;
  float lee=smoothstep(-.3,.9,dot(p.xz/max(r,1.),normalize(vec2(.8,.6))));
  float snow=smoothstep(.72,.9,n.y+.22*(grit-.5))*smoothstep(TOP*.86,TOP*.5,p.y+90.*grit)*(1.-.75*lee);
  vec3 rock=mix(vec3(.018,.02,.026),vec3(.055,.056,.062),grit);
  vec3 face=mix(rock,vec3(.55,.62,.7),snow);
  float shade=max(dot(n,moon),0.);
  vec3 lit=face*(vec3(.34,.42,.54)*shade+vec3(.028,.042,.06)+vec3(.007,.036,.030)*power*(.5+.5*n.y));
  // Lava finds the gullies: narrow bright threads near the vent, crusting and splitting lower down.
  vec2 u=p.xz/max(r,1.);
  float bearing=atan(u.x*face_dir.y-u.y*face_dir.x,dot(u,face_dir));
  float down=clamp((r-RIM)/1500.,0.,1.);
  float heat=0.;
  for(int k=0;k<4;k++){
   float id=float(k);
   float lane=(id-1.4)*.42+(vn(vec2(r*.0042,id*7.3))-.5)*mix(.1,.42,down);
   float off=abs(bearing-lane)*r;
   float wide=mix(20.,7.,down)*(.7+.6*vn(vec2(r*.02,id+3.)));
   float reach=smoothstep(.55+.4*h21(vec2(id,4.)),.2,down);
   float crust=.35+.9*vn(vec2(r*.045-t*.5,id*3.+off*.03));
   heat+=(smoothstep(wide,wide*.25,off)*crust+.10*exp(-off/70.))*reach;
  }
  lit+=vec3(2.6,.55,.06)*heat;
  // The open vent lights the lip and the near slope.
  lit+=vec3(1.5,.4,.07)*exp(-abs(r-RIM*.8)/90.)*smoothstep(TOP*.72,TOP,p.y)*(.7+.3*sin(t*3.1+3.*vn(vec2(t*2.,1.))));
  lit=mix(lit,vec3(.03,.05,.07)+vec3(.006,.026,.022)*power,1.-exp(-hit*.00006));
  // Cloud laps the foot, and heads standing nearer hide it.
  float lap=smoothstep(-12.,48.,p.y+peak.y-deck-RELIEF*cloud_at(p.xz+peak.xz,t,1.).r)*smoothstep(-90.,30.,far-hit);
  col=mix(col,lit,lap);
 }
 // The ash column leans downwind and spreads as it climbs; marched as a volume, lit by the moon and the vent.
 // Its sections are level discs, so the ray's nearest pass is found against the leaning axis itself.
 float flat2=max(dot(d.xz,d.xz),1e-4),up0=800.,reachy=0.;
 for(int i=0;i<4;i++){
  reachy=dot(vec2(.34,-.25)*up0*(.4+up0*.00042)-o.xz,d.xz)/flat2;
  up0=clamp(o.y+d.y*reachy-TOP,0.,5000.);
 }
 if(reachy>0.){
  vec3 mid=o+d*reachy;
  float rad0=95.+.36*up0;
  vec2 lean0=vec2(.34,-.25)*up0*(.4+up0*.00042);
  vec3 vent=vec3(0.,TOP+30.,0.)-o;
  float glow=length(vent-d*max(dot(vent,d),0.));
  if(hit<0. || hit>length(vent)-200.) col+=vec3(1.,.33,.06)*(.5*exp(-glow/240.)+1.8*exp(-glow/38.));
  if(length(mid.xz-lean0)<rad0*1.9 && mid.y>TOP-300. && mid.y<TOP+5200.){
   const int M=13;
   float span=rad0*2.;
   float step_=2.*span/float(M);
   float through=1.;
   vec3 sum=vec3(0.);
   for(int i=0;i<M;i++){
    float tt=reachy-span+step_*(float(i)+jit);
    if(tt<0.) continue;
    if(hit>0. && tt>hit) break;
    vec3 p=o+d*tt;
    float up=p.y-TOP+50.;
    if(up<0. || up>3400.) continue;
    float rad=95.+.36*up;
    vec2 local=(p.xz-vec2(.34,-.25)*up*(.4+up*.00042))/rad;
    float off=length(local);
    if(off>1.9) continue;
    // Cells keep their shape relative to the widening column and roll upward.
    vec3 g=vec3(local*1.5,log(rad)*3.4-t*.055);
    float n=vn3(g*1.3)*.55+vn3(g*2.9+4.)*.29+vn3(g*6.1+9.)*.16;
    float dens=smoothstep(.0,.42,1.-off*.86+(n-.5)*1.5-.22)*(1.-smoothstep(1500.,3400.,up))*smoothstep(1.9,1.5,off)*smoothstep(1.,.6,abs(tt-reachy)/span);
    if(dens<.01) continue;
    // One step towards the moon tells the lit crown of a billow from its shaded side.
    vec3 g2=g+vec3(moon.xz*.34,.22);
    float n2=vn3(g2*1.3)*.55+.145;
    float relief=clamp(.42+(n*.84-n2+.04)*2.7,.05,1.);
    vec3 ash=vec3(.085,.092,.108)*(.25+1.7*relief)+vec3(.004,.03,.018)*power;
    ash+=vec3(1.5,.36,.05)*exp(-up/330.)*(.25+1.3*n*n)*(1.2-relief*.5);
    float alpha=1.-exp(-dens*step_/rad*5.5);
    sum+=through*alpha*ash;
    through*=1.-alpha;
    if(through<.02) break;
   }
   col=col*through+sum;
  }
 }
 return col;
}
// jit offsets the height samples per pixel and per frame: fixed heights draw each curtain as
// n separate stripes near the horizon, where neighbouring samples land far apart.
vec3 aurora(vec3 d,float t,int n,float jit){
 vec3 c=vec3(0.);
 float inv=1./max(d.y,.04);
 float tall=1.3*smoothstep(0.,.32,d.y); // low curtains are far off: a full height there would skip whole bands between samples
 for(int i=0;i<n;i++){
  float f=(float(i)+jit)/float(n);
  vec2 p=d.xz*inv*(1.+tall*f)+vec2(4.,-2.);
  float a=curtain(p,t);
  // Oxygen green at the foot, cyan above, a violet-red fringe at the top.
  vec3 hue=mix(vec3(.12,1.,.42),vec3(.1,.75,.9),smoothstep(.25,.7,f));
  hue=mix(hue,vec3(.75,.2,.9),smoothstep(.65,1.,f));
  c+=hue*a*(1.-f*.55);
 }
 return c/float(n)*smoothstep(.02,.22,d.y)*3.2;
}
// The collider: a lit ring on the plain with brighter stations, diffused under cloud.
vec3 collider(vec3 d,float tt){
 vec2 rv=cam.xz+d.xz*tt-ring_c;
 float rd=abs(length(rv)-ring_r);
 float wd=10.+tt*.006+cloud*120.;
 float ang=atan(rv.y,rv.x);
 float st=pow(.5+.5*cos(ang*24.),24.);
 vec3 rc=vec3(.35,.9,1.)*(exp(-rd/wd)*(1.2+5.*st)+.25*exp(-rd/(wd*8.)))*mix(1.,.35,cloud);
 rc+=vec3(1.,.55,.2)*st*exp(-rd/(wd*2.))*1.5*(1.-cloud);
 return rc*exp(-tt*.00012);
}
// The cloud sea: baked billows (hekla_cloud.png) stood up to their real height and met by stepping the ray down onto
// them, so near heads hide what is behind and slide past as the road climbs. tt returns the distance.
vec3 clouds(vec3 d,float t,int n,out float tt){
 float y0=cam.y-deck,dn=max(-d.y,.0005);
 float last=y0/dn;
 tt=max((y0-RELIEF)/dn,0.);
 if(n==0) tt=y0/dn;
 float lod=0.;
 vec4 s=vec4(.4);
 for(int i=0;i<max(n,1);i++){
  lod=log2(max(tt*.00035/sqrt(dn),1.));
  s=cloud_at(cam.xz+d.xz*tt,t,lod);
  float gap=y0-dn*tt-s.r*RELIEF;
  if(n==0 || gap<.5+tt*.001) break;
  tt=min(tt+gap/(dn+.62),last);
 }
 return cloud_light(s,cam.xz+d.xz*tt,t,lod,tt,power);
}
vec3 ground(vec3 d,float t,int n,out float tt){
 tt=max(cam.y-plain_y,3.)/max(-d.y,.0005);
 vec3 ring=collider(d,tt);
 vec3 col=vec3(0.);
 if(cloud<1.){
  vec2 hit=cam.xz+d.xz*tt;
  float n2=fbm(hit*.004)+.5*fbm(hit*.019);
  col=vec3(.035,.06,.085)*(.6+.6*n2)+vec3(.014,.052,.042)*power*(.5+.5*vn(hit*.0015+t*.01));
  col=mix(col,vec3(.03,.05,.08),(1.-exp(-tt*.00022))*.85);
 }
 if(cloud>0.) col=mix(col,clouds(d,t,n,tt),cloud);
 return col+ring*mix(1.,exp(-tt*.00022),.85);
}
void sky(){
 vec3 d=normalize(EYEDIR);
 float t=TIME;
 vec3 col;
 float far=1e6;
 if(d.y<0.){
  col=ground(d,t,AT_CUBEMAP_PASS?0:16,far);
 }else{
  vec3 s=starfield(d);
  col=vec3(.004,.008,.02)+vec3(.012,.03,.045)*pow(1.-d.y,5.)+s*1.2*smoothstep(.0,.25,d.y);
  col+=aurora(d,t,AT_CUBEMAP_PASS?6:14,AT_CUBEMAP_PASS?.5:fract(52.9829189*fract(dot(FRAGCOORD.xy+5.588238*mod(floor(t*60.),64.),vec2(.06711056,.00583715)))))*power;
  // Glow standing over the collider ring where it meets the horizon.
  if(d.y<.1) col+=max(collider(d,max(cam.y-plain_y,3.)/(d.y+.004))-vec3(.08),vec3(0.))*exp(-d.y*55.)*.6;
  float az=atan(d.x,-d.z);
  col+=vec3(1.,.32,.06)*ember*exp(-d.y*7.)*(.6+.4*vn(vec2(az*9.,t*.5)));
 }
 // Horizon haze joins the two halves.
 vec3 haze=vec3(.024,.044,.066)+vec3(.004,.022,.017)*power+vec3(.30,.10,.025)*ember;
 col=mix(col,haze,exp(-abs(d.y)*38.)*.8);
 // The ranges 11 to 25 km off. Seen from the summit their feet are under the cloud.
 float lift=d.y/max(length(d.xz),.05);
 if(lift>0. && lift<.1){
  float px=length(fwidth(d));
  vec4 r=textureLod(range_map,vec2(atan(d.x,-d.z)/6.2831853+.5,1.-(lift+.018*cloud)*10.),max(0.,log2(px*1304.)));
  vec3 face=vec3(.15,.19,.255)*r.r+(vec3(.026,.042,.058)+vec3(.003,.026,.016)*power+vec3(.10,.03,.006)*ember)*r.g;
  face=mix(face,haze,1.-exp(-.18-.75*r.b));
  face=mix(face,haze,exp(-lift*mix(150.,75.,cloud)));
  col=mix(col,face,r.a);
 }
 if(cloud>.01 && !AT_CUBEMAP_PASS) col=mix(col,volcano(col,d,fract(52.9829189*fract(dot(FRAGCOORD.xy+5.588238*mod(floor(t*60.),64.),vec2(.06711056,.00583715)))),t,far),cloud);
 COLOR=col;
}
