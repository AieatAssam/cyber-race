shader_type spatial;
render_mode cull_disabled;
// Lava pouring over a lip: thick ropes that part below the lip, wander, merge and carry rafts of dark skin down.
// UV = metres across and along the run; UV2 = 0..1 across and down (kit pours have none).
uniform bool sheet=true;
uniform sampler2D crust_map:repeat_enable,filter_linear_mipmap_anisotropic; // as hekla_lava
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
// One set of ropes about w metres apart: round section 0..1 across each, and its id.
vec2 ropes(vec2 uv,vec2 uv2,float w,float k,float gone){
 float m=(uv.x+(vn(vec2(uv.x*.15+k,uv.y*.04))-.5)*4.5+(vn(vec2(uv.x*.7+k,uv.y*.13))-.5)*w*.9+(vn(vec2(uv.x*2.3,uv.y*.5+k))-.5)*w*.28)/w;
 float id=floor(m),x=(m-id-.5+.16*(h21(vec2(id,k))-.5))/(.36+.13*h21(vec2(k,id)));
 float lip=1.-smoothstep(.02,.20,uv2.y+.10*h21(vec2(id,k+5.))); // still one sheet as it goes over
 float side=1.-smoothstep(0.,.55,min(uv2.x,1.-uv2.x)*2.);
 float gap=smoothstep(gone-.16,gone+.16,1.-vn(vec2(id*7.7+k,uv.y*.013+k))+.38*side)*(1.-lip);
 return vec2(clamp(1.-x*x*(1.-.85*lip)-1.4*gap,0.,1.),id);
}
void vertex(){
 if(sheet){
  float a=ropes(UV,UV2,1.9,0.,.86).x,b=ropes(UV,UV2,1.,31.,.58).x;
  VERTEX+=NORMAL*max(sqrt(a)*.95,sqrt(b)*.55+.15*sqrt(a));
 }
}
void fragment(){
 float down=sheet?UV2.y:.2;
 vec2 a=vec2(.6,1.),b=vec2(0.);
 if(sheet){a=ropes(UV,UV2,1.9,0.,.86);b=ropes(UV,UV2,1.,31.,.58);}
 float round_=sqrt(max(a.x,b.x*.8));
 float edge=min(UV2.x,1.-UV2.x);
 // The worn lip curls up at both ends; the melt runs only in its hollow.
 if(sheet&&(round_<.22||edge<max(.012,(.20+.10*vn(vec2(UV.x*1.7,4.)))*(1.-smoothstep(.01,.12,down))))) discard;
 float id=b.x*.8>a.x?b.y+40.:a.y;
 float run=UV.y-TIME*(6.+1.5*h21(vec2(id,2.)));
 // Skin forms on the way down, tears into rafts and stretches along the rope; heat shows in the tears.
 vec4 c=texture(crust_map,vec2(UV.x/15.+id*.37,run/58.));
 float seam=1.-smoothstep(.02,.30,c.r*c.r);
 float skin=vn(vec2(UV.x*.8+id*3.,run*.085))*.55+vn(vec2(UV.x*2.4,run*.33+id))*.30+vn(vec2(UV.x*6.,run*1.1))*.15;
 float raft=smoothstep(.02,.11,skin+.20*down+.06*(c.a-.5)-.55);
 float fold=vn(vec2(UV.x*4.2+c.b*1.5,run*.22))*.6+vn(vec2(UV.x*9.5,run*.5+id))*.4;
 float hot=.77-.15*down-.10*h21(vec2(id,8.));
 hot*=mix(.40,1.,smoothstep(.22,.85,round_)); // the margins chill first
 hot*=.74+.44*fold;
 hot=mix(hot,.10+.10*fold+.24*seam*fold+.06*c.b,raft*.95);
 ALBEDO=vec3(.035)*(.4+c.b);
 ROUGHNESS=.7;
 // Black-body colours, as hekla_lava.
 EMISSION=vec3(5.5*pow(hot,1.6),3.6*pow(hot,3.8),1.1*pow(hot,8.));
}
