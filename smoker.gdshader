shader_type spatial;
render_mode unshaded,cull_back,depth_draw_never,shadows_disabled;
// Black smoker: mineral smoke boiling out of a vent, ember-lit at the mouth, going dark and
// ragged as it widens. A cone seen side-on; the silhouette dissolves into the noise.
varying vec3 at;
varying float seed;
float h(vec3 p){p=fract(p*.1031);p+=dot(p,p.zyx+31.32);return fract((p.x+p.y)*p.z);}
float vn(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),
  mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z);}
void vertex(){
 seed=fract(dot(MODEL_MATRIX[3].xyz,vec3(.17,.11,.23)));
 float up=1.-UV.y*2.; // the cylinder's side is the upper half of its UV
 at=vec3(VERTEX.x,VERTEX.y+12.,VERTEX.z);
 float r=up*up;
 VERTEX.x+=r*2.2*sin(TIME*.5+seed*40.+up*3.);
 VERTEX.z+=r*1.6*cos(TIME*.4+seed*30.+up*2.6);
}
void fragment(){
 float up=clamp(at.y/24.,0.,1.);
 vec3 p=vec3(at.xz*mix(2.4,1.1,up),at.y*.3-TIME*mix(2.2,1.2,up)).xzy+seed*50.;
 float n=vn(p)*.55+vn(p*2.3+7.)*.3+vn(p*4.9+3.)*.15;
 float face=abs(dot(normalize(NORMAL),VIEW));
 float body=smoothstep(.3,.98,face+1.1*(n-.5));
 float glow=exp(-up*7.);
 ALBEDO=mix(vec3(.012,.03,.038),vec3(.07,.12,.13),n)+vec3(1.9,.52,.1)*glow*(.35+1.1*n);
 ALPHA=body*smoothstep(.15,.55,n+.35*(1.-up))*(1.-smoothstep(.45,1.,up))*smoothstep(0.,.06,up)*.85;
}
