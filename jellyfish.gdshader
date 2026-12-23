shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
// Living jelly: nearly clear head-on and bright where the bell turns edge-on, with radial
// canals, a beaded lip and four gonad rings inside. It swims in quick beats and slow glides.
instance uniform vec4 tint:source_color=vec4(1.);
instance uniform float phase=0.;
instance uniform float drift=0.;
uniform float motion=1.;
varying float part;
varying float beat;
varying vec3 hue;
float squeeze(float t){float c=fract(t);return smoothstep(0.,.22,c)*(1.-smoothstep(.22,1.,c));}
void vertex(){
 part=UV2.x;
 vec3 at=MODEL_MATRIX[3].xyz;
 float seed=phase+fract(sin(dot(at.xz,vec2(12.9898,78.233)))*43758.5453)*9.;
 float t=TIME*motion*.42+seed;
 float v=UV.y;
 if(part<.5){
  float s=squeeze(t-v*.12);
  VERTEX.xz*=1.-.3*s*v*v;
  VERTEX.y*=1.+.16*s;
 }else{
  float size=length(VERTEX)/(1.+2.*v);
  float s=squeeze(t-.15-v*.5);
  VERTEX.xz*=1.-.25*s*(1.-v*.5);
  VERTEX.y+=size*.3*s*v;
  VERTEX.x+=size*sin(t*4.-v*5.+seed)*v*.34;
  VERTEX.z+=size*cos(t*3.3-v*4.+seed)*v*.34;
 }
 VERTEX.y+=drift*sin(t*1.5);
 beat=squeeze(t-v*.35);
 hue=COLOR.rgb*tint.rgb;
}
void fragment(){
 float face=abs(dot(normalize(NORMAL),VIEW));
 float a;float white;
 if(part<.5){
  float rim=pow(1.-face,2.2);
  float ang=UV.x*TAU;
  float canal=smoothstep(.09,.0,abs(fract(UV.x*16.+.07*sin(UV.y*9.))-.5))*smoothstep(.45,.9,UV.y);
  float lip=smoothstep(.86,.97,UV.y)*(.6+.4*smoothstep(.3,.0,abs(fract(UV.x*48.)-.5)));
  float q=mod(ang,PI*.5)-PI*.25;
  vec2 p=UV.y*vec2(cos(q),sin(q));
  float ring=smoothstep(.055,.0,abs(length(p-vec2(.27,0.))-.11))*step(UV.y,.5);
  a=.045+.5*rim+.13*canal+.3*lip+.34*ring;
  white=.12+.4*rim+.2*lip;
 }else if(part<1.5){
  float frill=smoothstep(.25,.5,abs(UV.x-.5));
  a=(.09+.26*frill)*(1.-UV.y*UV.y);
  white=.2+.3*frill;
 }else{
  a=.4*(1.-UV.y)*(.5+.5*smoothstep(.4,.1,abs(fract(UV.y*18.)-.5)));
  white=.1;
 }
 ALBEDO=mix(hue,vec3(.85,.95,1.),white)*(.65+.55*beat);
 ALPHA=clamp(a*(.8+.5*beat),0.,.85);
}
