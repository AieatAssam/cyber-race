shader_type spatial;
render_mode unshaded,cull_front,depth_test_disabled,depth_draw_never,shadows_disabled,fog_disabled;
// A storm wave exploding against the sea wall: a marched volume of aerated spray, so it is the
// same water from outside and from inside. As at a real sea wall there is no curling barrel: the
// burst runs along the wall, shoots up in torn jets and blows across the deck as mist.
// Local metres: +x sea (wall at 14), y above the deck, +z back along the road.
uniform sampler3D noise:repeat_enable,filter_linear;
uniform sampler2D depth_tex:hint_depth_texture,filter_nearest;
uniform float flash=0.;
uniform vec3 light:source_color=vec3(.78,.87,.92);
uniform vec3 shade:source_color=vec3(.15,.2,.24);
uniform int steps=20;
instance uniform float age=-1.;  // seconds since the burst began at the near end
instance uniform float seed=0.;
instance uniform float power=1.; // height of the jets, 1 for the big strike
const vec3 LO=vec3(-15.,-3.,-42.),HI=vec3(18.,27.,42.);
varying vec3 eye;
varying vec3 at;
void vertex(){
 eye=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;
 at=VERTEX;
}
float density(vec3 p,out float relief){
 relief=.5;
 float tau=age-(42.-p.z)/120.;
 if(tau<=0.) return 0.;
 // Jets of uneven height; each parcel climbs, stalls and falls back.
 float along=p.z/84.+.5;
 float j=texture(noise,vec3(p.z/60.+seed,.31,.7)).r*.55+texture(noise,vec3(p.z/17.+p.x*.02,.62,seed)).r*.45;
 float climb=tau/.8; climb=climb<1.?climb*(2.-climb):1.-.4*(climb-1.)*(climb-1.);
 float top=(3.+34.*smoothstep(.25,.8,j))*power*climb*smoothstep(0.,.14,along)*smoothstep(1.,.86,along);
 if(top<=.4||p.y>top) return 0.;
 float h=clamp(p.y/top,0.,1.);
 // The wind carries the crown over the road first; the foot follows as it collapses.
 float edge=14.-tau*mix(9.+18.*tau,34.,smoothstep(0.,.7,h))*mix(.6,1.,power);
 float body=smoothstep(edge-1.5,edge+3.5,p.x)*smoothstep(17.,14.,p.x);
 if(body<=0.) return 0.;
 // Streaked upward while it climbs, billowing once it hangs.
 float lift=min(tau,.9)*16.-max(tau-.9,0.)*7.;
 float stretch=mix(.22,.8,smoothstep(.2,1.1,tau));
 vec3 q=vec3((p.x+tau*13.)*.055,(p.y-lift)*.075*stretch,p.z*.075)+seed;
 float n=texture(noise,q).r*.52+texture(noise,q*2.9+.37).r*.3+texture(noise,q*8.3+.71).r*.18;
 relief=clamp(.5+(n-texture(noise,q+vec3(.03,.07,-.04)).r*.62-.19)*5.,0.,1.);
 float torn=mix(.36,.6,h*h)+.17*smoothstep(.35,1.1,tau);
 float d=smoothstep(torn,torn+.13,n+.22*(1.-h)*(1.-smoothstep(.3,1.1,tau)));
 return d*body*smoothstep(1.,.75,h)*exp(-1.5*max(tau-.75,0.));
}
void fragment(){
 vec3 ray=at-eye;
 float len=length(ray); ray/=len;
 vec3 a=(LO-eye)/ray,b=(HI-eye)/ray;
 vec3 lo=min(a,b),hi=max(a,b);
 float t0=max(max(lo.x,lo.y),max(lo.z,0.)),t1=min(hi.x,min(hi.y,hi.z));
 float z=texture(depth_tex,SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
 z=z*2.-1.;
#endif
 vec4 sp=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,z,1.);
 t1=min(t1,length(sp.xyz/sp.w));
 if(t1<=t0) discard;
 float jitter=fract(52.9829189*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
 float through=1.; vec3 sum=vec3(0.);
 float prev=t0;
 for(int i=0;i<steps;i++){
  // Samples crowd toward the camera, where the detail is.
  float f=(float(i)+jitter)/float(steps); f*=mix(f,1.,.45);
  float t=mix(t0,t1,f); float dt=t-prev; prev=t;
  float relief; vec3 p=eye+ray*t;
  float d=density(p,relief);
  if(d>.004){
   // Thinner right in front of the lens, so the player's own car stays readable.
   float a1=1.-exp(-d*dt*.6*mix(.12,1.,smoothstep(5.,20.,t)));
   vec3 c=mix(shade,light,clamp(relief*.7+.35*d*through,0.,1.))*(1.+flash*.6);
   sum+=through*a1*c; through*=1.-a1;
   if(through<.02) break;
  }
 }
 ALPHA=1.-through;
 if(ALPHA<.004) discard;
 ALBEDO=sum/ALPHA;
}
