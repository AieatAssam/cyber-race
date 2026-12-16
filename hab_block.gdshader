shader_type spatial;
// Hab blocks and terraces: sintered ceramic with a world-space grid of lit windows.
uniform vec3 base:source_color=vec3(.78,.76,.72);
uniform vec3 warm:source_color=vec3(1.,.78,.5);
uniform vec3 cool:source_color=vec3(.6,.85,1.);
varying vec3 wp;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz);}
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void fragment(){
 vec3 n=abs(wn);
 vec2 uv=n.x>n.z?wp.zy:wp.xy;
 vec2 cell=floor(uv/vec2(3.2,3.6));
 vec2 f=fract(uv/vec2(3.2,3.6));
 float win=step(.18,f.x)*step(f.x,.82)*step(.28,f.y)*step(f.y,.78)*step(n.y,.5);
 float on=step(.35,hash(cell+floor(wp.y*.0)));
 vec3 lamp=mix(warm,cool,step(.8,hash(cell*1.7)));
 ALBEDO=mix(base*(.85+.15*hash(cell)),vec3(.04,.05,.07),win);
 ROUGHNESS=mix(.8,.1,win);
 EMISSION=lamp*win*on*2.6;
}
