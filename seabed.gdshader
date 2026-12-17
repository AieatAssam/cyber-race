shader_type spatial;
// Seabed sand and rock with animated caustics fading with depth. COLOR.r trench (black
// basalt), COLOR.g reef (pale coral sand), COLOR.b drowned city silt.
uniform float caustic=1.;
varying vec3 wp;
varying vec3 vc;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;vc=COLOR.rgb;}
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
float cells(vec2 p){
 vec2 i=floor(p),f=fract(p);float m=1.;
 for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){vec2 g=vec2(float(x),float(y));
  vec2 o=vec2(h21(i+g),h21(i+g+7.));o=.5+.45*sin(TIME*.9+6.28*o);
  m=min(m,length(g+o-f));}
 return m;}
void fragment(){
 vec2 p=wp.xz;
 float n=vn(p*.15)*.6+vn(p*.9)*.3+vn(p*4.)*.1;
 float ripple=sin(p.x*.9+vn(p*.2)*6.)*.5+.5;
 vec3 sand=vec3(.38,.36,.3)*(.75+.4*n)*(.9+.1*ripple);
 vec3 reef=vec3(.55,.5,.45)*(.8+.3*n);
 vec3 silt=vec3(.22,.24,.22)*(.7+.4*n);
 vec3 basalt=vec3(.05,.05,.06)*(.6+.8*n);
 vec3 c=mix(sand,reef,vc.g);
 c=mix(c,silt,vc.b);
 c=mix(c,basalt,vc.r);
 ALBEDO=c;
 ROUGHNESS=.95;
 float depth=clamp(-wp.y/70.,0.,1.);
 float k=pow(1.-cells(p*.22),5.)+.6*pow(1.-cells(p*.45+3.),6.);
 EMISSION=vec3(.35,.85,.8)*k*caustic*(1.-depth)*(1.-vc.r)*1.6;
 NORMAL_MAP=normalize(vec3(vn(p*1.1)-.5,vn(p*1.1+5.)-.5,2.))*.5+.5;
}
