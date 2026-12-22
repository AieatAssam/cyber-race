shader_type spatial;
render_mode cull_disabled;
// Lava. Crust plates (cellular) drift on the flow, tearing open into bright cracks; the
// melt between is a warped field with convective upwellings. Emission follows a black-body
// ramp. world=true: the lake, mapped in world xz with a slow swirl. Otherwise UV = metres
// across / along and the crust runs down +V (rivers, falls, the tube channel).
uniform bool world=false;
uniform float speed=3.;
uniform float scale=.12;
uniform float heat=1.;
uniform float crusted=.5;
uniform bool edge_fade=false;
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
vec2 h22(vec2 p){return fract(sin(vec2(dot(p,vec2(127.1,311.7)),dot(p,vec2(269.5,183.3))))*43758.5453);}
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
// Distance to the nearest cell edge, and a per-cell random.
vec2 cells(vec2 p){
 vec2 i=floor(p),f=fract(p); float d1=8.,d2=8.,id=0.;
 for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
  vec2 g=vec2(float(x),float(y)); vec2 o=h22(i+g);
  float d=length(g+o-f);
  if(d<d1){d2=d1;d1=d;id=h21(i+g+3.);}else if(d<d2){d2=d;}
 }
 return vec2(d2-d1,id);
}
vec3 ramp(float t){
 return vec3(1.,.02,.0)*smoothstep(.0,.35,t)*.5+vec3(1.,.28,.02)*smoothstep(.2,.7,t)*2.5+vec3(1.,.75,.3)*smoothstep(.6,1.,t)*7.;
}
void fragment(){
 float t=TIME;
 vec2 p; vec2 fl;
 if(world){p=wp.xz*scale; fl=vec2(sin(p.y*.3+t*.02),cos(p.x*.27-t*.017))*.5*t*speed*.02+vec2(t*speed*.012,0.);}
 else{p=UV*scale*vec2(1.,.45); fl=vec2(0.,-t*speed*scale*.45);}
 vec2 warp=vec2(vn(p*1.3+t*.05),vn(p*1.3+7.-t*.04))-.5;
 vec2 q=p+fl+warp*.6;
 vec2 c=cells(q*1.1);
 vec2 c2=cells(q*2.7+c.y*3.);
 float melt=vn(q*.6+warp*2.+t*.06)*.6+vn(q*2.2-t*.1)*.4;
 // A plate is crusted or open melt; cracks glow along every edge.
 float plate=1.-smoothstep(crusted-.08,crusted+.08,c.y*.6+melt*.4);
 float edge=smoothstep(.09,.0,c.x)+.5*smoothstep(.05,.0,c2.x)*(.4+.6*melt);
 float streak=vn(q*vec2(7.,.5))*.6+vn(q*vec2(19.,1.3))*.4;
 float temp=clamp(mix(edge*.9+.05*melt,.38+.4*melt+.3*streak*streak,1.-plate),0.,1.)*heat;
if(edge_fade)temp*=smoothstep(0.,.3,min(UV2.x,1.-UV2.x))*.9+.1;
 float crust=plate*(1.-smoothstep(.0,.25,edge));
 if(!world&&speed>12.){
  // A free fall: ropes of melt with a white-hot heart, skinned over by torn dark rafts that stretch as they drop.
  float u=UV.x*.9+(vn(vec2(UV.x*.35,UV.y*.05-t*speed*.05))-.5)*2.2;
  float y=UV.y-t*speed;
  float rope=vn(vec2(u*.9,y*.07))*.68+vn(vec2(u*2.4,y*.16+7.))*.32;
  float raft=smoothstep(.6,.74,vn(vec2(u*1.7+3.,y*.11))*.6+vn(vec2(u*4.6,y*.3))*.4);
  float mid=edge_fade?smoothstep(0.,.42,min(UV2.x,1.-UV2.x)+.16*(rope-.5)):.8;
  temp=clamp((.2+rope*1.05)*(.22+.9*mid)*(1.-.5*raft),0.,1.);
  crust=max(raft*.6,1.-smoothstep(.08,.3,temp));
 }
 ALBEDO=vec3(.025,.02,.02)*crust*(.6+.8*vn(q*9.));
 ROUGHNESS=mix(.35,.95,crust);
 float hh=crust*(.5+.3*vn(q*9.))-edge*.2;
 vec3 dpx=dFdx(VERTEX),dpy=dFdy(VERTEX);
 vec3 r1=cross(dpy,NORMAL),r2=cross(NORMAL,dpx);
 float det=dot(dpx,r1);
 NORMAL=normalize(abs(det)*NORMAL-.6*sign(det)*(dFdx(hh)*r1+dFdy(hh)*r2));
 EMISSION=ramp(temp)*(.8+.2*sin(t*2.+c.y*40.));
}
