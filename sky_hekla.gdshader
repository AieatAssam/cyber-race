shader_type sky;
// HEKLA DEEP sky: polar night. Stars, a moving aurora (vertical curtains extruded from
// drifting warped bands, sampled at several heights along the ray), far ranges, and below
// the horizon a snow plain or cloud sea found by a ray-plane hit from the real camera
// position, so the particle-collider ring painted on it keeps true perspective and parallax.
uniform sampler2D stars:source_color,repeat_enable,filter_linear_mipmap;
uniform vec3 cam=vec3(0.,120.,0.);
uniform float plain_y=112.;
uniform vec2 ring_c=vec2(1400.,-5200.);
uniform float ring_r=2500.;
uniform float cloud=0.;   // 0 snow plain (tundra), 1 cloud sea (summit)
uniform float power=1.;   // aurora strength
uniform float ember=0.;   // eruption glow low in the sky
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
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
// jit offsets the height samples per pixel and per frame: fixed heights draw each curtain as
// n separate stripes near the horizon, where neighbouring samples land far apart.
vec3 aurora(vec3 d,float t,int n,float jit){
 vec3 c=vec3(0.);
 float inv=1./max(d.y,.04);
 for(int i=0;i<n;i++){
  float f=(float(i)+jit)/float(n);
  vec2 p=d.xz*inv*mix(1.,2.3,f)+vec2(4.,-2.);
  float a=curtain(p,t);
  // Oxygen green at the foot, cyan above, a violet-red fringe at the top.
  vec3 hue=mix(vec3(.12,1.,.42),vec3(.1,.75,.9),smoothstep(.25,.7,f));
  hue=mix(hue,vec3(.75,.2,.9),smoothstep(.65,1.,f));
  c+=hue*a*(1.-f*.55);
 }
 return c/float(n)*smoothstep(.02,.22,d.y)*3.2;
}
vec3 ground(vec3 d,float t){
 float tt=max(cam.y-plain_y,3.)/max(-d.y,.0005);
 vec2 hit=cam.xz+d.xz*tt;
 float far=1.-exp(-tt*.00022);
 float n=fbm(hit*.004)+.5*fbm(hit*.019);
 vec3 snow=vec3(.035,.06,.085)*(.6+.6*n)+vec3(.02,.09,.06)*power*(.5+.5*vn(hit*.0015+t*.01));
 // Cloud sea: billowed tops catching moon and aurora, dark gaps between the cells.
 vec2 cp=hit*.0011+vec2(t*.003,0.);
 float bil=0.,lit=0.,am=.5;
 for(int i=0;i<4;i++){bil+=am*(1.-abs(2.*vn(cp)-1.));lit+=am*(1.-abs(2.*vn(cp+vec2(.35,.2))-1.));cp=cp*2.13+4.7;am*=.5;}
 float top=smoothstep(.42,.78,bil);
 vec3 cl=mix(vec3(.008,.014,.028),(vec3(.3,.38,.46)+vec3(.04,.26,.15)*power)*(.45+2.6*clamp(bil-lit+.12,0.,.5)),top);
 cl+=vec3(1.,.36,.08)*ember*top*.9*exp(-tt*.0008);
 vec3 col=mix(snow,cl,cloud);
 // The collider: a lit ring on the plain with brighter stations, diffused under cloud.
 vec2 rv=hit-ring_c;
 float rd=abs(length(rv)-ring_r);
 float wd=10.+tt*.006+cloud*120.;
 float ang=atan(rv.y,rv.x);
 float st=pow(.5+.5*cos(ang*24.),24.);
 vec3 rc=vec3(.35,.9,1.)*(exp(-rd/wd)*(1.2+5.*st)+.25*exp(-rd/(wd*8.)))*mix(1.,.35,cloud);
 rc+=vec3(1.,.55,.2)*st*exp(-rd/(wd*2.))*1.5*(1.-cloud);
 col+=rc*exp(-tt*.00012);
 return mix(col,vec3(.03,.05,.08),far*.85);
}
void sky(){
 vec3 d=normalize(EYEDIR);
 float t=TIME;
 vec3 col;
 if(d.y<0.){
  col=ground(d,t);
 }else{
  vec2 su=vec2(atan(d.x,-d.z)/6.2832+.5,acos(d.y)/3.1416);
  vec3 s=texture(stars,su*vec2(2.,1.)).rgb;
  col=vec3(.004,.008,.02)+vec3(.012,.03,.045)*pow(1.-d.y,5.)+s*s*1.6*smoothstep(.0,.25,d.y);
  col+=aurora(d,t,AT_CUBEMAP_PASS?6:14,AT_CUBEMAP_PASS?.5:fract(52.9829189*fract(dot(FRAGCOORD.xy+5.588238*floor(t*60.),vec2(.06711056,.00583715)))))*power;
  // Far ranges on the horizon: black rock and pale snowfields under the aurora.
  float az=atan(d.x,-d.z);
  float ridge=.012+.05*vn(vec2(az*5.,1.))+.022*vn(vec2(az*17.,4.))+.008*vn(vec2(az*53.,7.));
  ridge*=1.+cloud*.7;
  float m=smoothstep(ridge,ridge-.004,d.y);
  vec3 mc=mix(vec3(.012,.018,.028),vec3(.06,.1,.12)+vec3(.02,.1,.06)*power,smoothstep(.3,.7,vn(vec2(az*40.,d.y*260.)))*smoothstep(.0,ridge,d.y));
  col=mix(col,mc,m);
  // Glow standing over the collider ring where it meets the horizon.
  vec3 g=ground(vec3(d.x,-d.y-.004,d.z),t);
  col+=max(g-vec3(.12),vec3(0.))*exp(-d.y*55.)*.6;
  col+=vec3(1.,.32,.06)*ember*exp(-d.y*7.)*(.6+.4*vn(vec2(az*9.,t*.5)));
 }
 // Horizon haze joins the two halves.
 col=mix(col,vec3(.03,.055,.08)+vec3(.01,.05,.035)*power,exp(-abs(d.y)*38.)*.8);
 COLOR=col;
}
