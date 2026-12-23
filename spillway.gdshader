shader_type spatial;
render_mode cull_disabled,depth_draw_never;
// A thin falling sheet: strands that stretch as they fall, holes where it tears, white at the foot.
varying vec3 local;
varying float seed;
void vertex(){local=VERTEX;seed=fract(dot(MODEL_MATRIX[3].xyz,vec3(.13,.31,.07)));}
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);}
void fragment(){
 float drop=.5-local.y;
 float fall=sqrt(drop+.02);
 vec2 p=vec2(local.z*34.+seed*90.,fall*9.-TIME*2.6);
 float broad=vn(p*vec2(.22,.6));
 float strand=vn(p)*.6+vn(p*vec2(2.7,1.7)+9.)*.4;
 float m=smoothstep(.3,.75,broad*.5+strand*.6);
 float foot=smoothstep(.7,1.,drop);
 ALBEDO=mix(vec3(.05,.16,.2),vec3(.62,.72,.76),m);
 EMISSION=mix(vec3(.01,.07,.1),vec3(.2,.38,.44),m)*(.5+foot);
 ROUGHNESS=.22;
 SPECULAR=.6;
 ALPHA=clamp(mix(.62,.08+.8*m,smoothstep(.05,.7,drop))+foot*.2,0.,.9)*(1.-smoothstep(.4,.5,abs(local.z)+.12*(strand-.5)));
}
