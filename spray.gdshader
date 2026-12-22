shader_type spatial;
render_mode unshaded,cull_front,depth_test_disabled,depth_draw_never,shadows_disabled,fog_disabled;
// A storm wave exploding against the sea wall: a marched volume of aerated spray, so it is the
// same water from outside and from inside. As at a real sea wall there is no curling barrel: the
// burst runs along the wall, shoots up in torn jets and blows across the deck as mist.
// Local metres: +x sea (wall at 14), y above the deck, +z back along the road.
uniform sampler3D noise:repeat_enable,filter_linear;
uniform sampler2D depth_tex:hint_depth_texture,filter_nearest;
uniform sampler2D blue:repeat_enable,filter_nearest; // blue noise, 64 x 64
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
// loose widens the torn edge: where water has left the jet as separate drops.
// Octaves finer than the marching step dt would only alias into a pattern, so they fade out.
float density(vec3 p,float loose,float dt,out float relief){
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
 float fine=1.-smoothstep(.8,2.6,dt);
 float n=texture(noise,q).r*.52+texture(noise,q*2.9+.37).r*.3+(fine>0.?mix(.5,texture(noise,q*8.3+.71).r,fine):.5)*.18;
 relief=clamp(.5+(n-texture(noise,q+vec3(.03,.07,-.04)).r*.62-.19)*5.,0.,1.);
 float torn=mix(.36,.6,h*h)+.17*smoothstep(.35,1.1,tau)-loose;
 float d=smoothstep(torn,torn+.13,n+.22*(1.-h)*(1.-smoothstep(.3,1.1,tau)));
 // Fine mist fills the space between the jets: whatever drives through it loses its edges.
 d=max(d,.13*(1.-loose*4.)*smoothstep(.1,.6,tau));
 return max(d,0.)*body*smoothstep(1.,.75,h)*exp(-1.5*max(tau-.75,0.));
}
float hash(vec3 p){p=fract(p*.1031);p+=dot(p,p.zyx+31.32);return fract((p.x+p.y)*p.z);}
// Water thrown clear of the jets: single drops on sheets across the road, fixed in the world, so
// they stream past at the car's speed and each keeps its place from frame to frame.
float drops(vec3 p,float z,float px){
 float tau=max(age-(42.-z)/120.,0.);
 float relief;
 float d=density(p,.17,0.,relief);
 if(d<.01) return 0.;
 float hit=0.;
 for(int k=0;k<2;k++){
  float size=k==0?.34:.15;
  vec2 q=vec2(p.x+tau*13.,(p.y-min(tau,.9)*16.+max(tau-.9,0.)*7.)*.62)/size;
  vec3 cell=vec3(floor(q),z*3.+float(k)*17.);
  float r=hash(cell);
  vec2 off=fract(q)-.5-(vec2(hash(cell+5.),hash(cell+9.))-.5)*.6;
  float rad=mix(.07,.2,r*r);
  float soft=max(px/size,.02);
  hit=max(hit,(1.-smoothstep(rad,rad+soft,length(off)))*min(1.,rad/soft)*step(hash(cell+13.),.75*d));
 }
 return hit;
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
 float jitter=fract(texelFetch(blue,ivec2(FRAGCOORD.xy)%64,0).r+.618034*mod(floor(TIME*60.),64.));
 float through=1.; vec3 sum=vec3(0.);
 float prev=t0;
 for(int i=0;i<steps;i++){
  // Samples crowd toward the camera, where the detail is.
  float f=(float(i)+jitter)/float(steps); f*=mix(f,1.,.45);
  float t=mix(t0,t1,f); float dt=t-prev; prev=t;
  float relief; vec3 p=eye+ray*t;
  float d=density(p,0.,dt,relief);
  if(d>.004){
   // Thinner right in front of the lens, so the player's own car stays readable.
   float a1=1.-exp(-d*dt*.6*mix(.12,1.,smoothstep(5.,20.,t)));
   vec3 c=mix(shade,light,clamp(relief*.7+.35*d*through,0.,1.))*(1.+flash*.6);
   sum+=through*a1*c; through*=1.-a1;
   if(through<.02) break;
  }
 }
 // Nearest sheets last, over the mist behind them.
 float first=ray.z<0.?floor((eye.z+ray.z*t0)/5.5):ceil((eye.z+ray.z*t0)/5.5);
 for(int k=5;k>=0;k--){
  float zk=(first+(ray.z<0.?-1.:1.)*float(k))*5.5;
  float t=(zk-eye.z)/(abs(ray.z)<.02?.02:ray.z);
  if(t<max(t0,1.5)||t>t1) continue;
  float a1=drops(eye+ray*t,zk,t*1.6/(VIEWPORT_SIZE.y*PROJECTION_MATRIX[1][1]))*.85*smoothstep(1.5,5.,t);
  sum=mix(sum,light*(1.1+flash*.6),a1); through*=1.-a1;
 }
 ALPHA=1.-through;
 if(ALPHA<.004) discard;
 ALBEDO=sum/ALPHA;
}
