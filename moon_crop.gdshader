shader_type spatial;
render_mode cull_disabled;
// moon_farm.glb. COLOR is the vertex colour; UV.x is the part flag (0 foliage, .25 foliage under grow lights, 1 fruit, 2 structure,
// 3 emissive, 4 window). UV.y is the sway weight from the root, or the height up a window pane.
uniform float energy=3.;
// Habitat cliff only: lamplight bounced off the decks, strongest under each 4 m storey's soffit.
uniform float wash=0.;
uniform sampler2D stone:repeat_enable,filter_linear_mipmap_anisotropic;
varying float flag;
varying float height;
varying float storey;
varying vec3 wp;
varying vec3 wn;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void vertex(){
 flag=UV.x;
 height=UV.y;
 storey=VERTEX.y*.25;
 float sw=UV.x<1.5?UV.y*UV.y:0.;
 if(sw>0.){
  vec3 w=(MODEL_MATRIX*vec4(0.,0.,0.,1.)).xyz;
  float t=TIME*1.1+w.x*.13+w.z*.09;
  float a=sw*(.035+.02*sin(t*2.7));
  VERTEX.x+=sin(t)*a;
  VERTEX.z+=cos(t*.83)*a*.6;
 }
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
 vec3 c=COLOR.rgb;
 ALBEDO=c;
 ROUGHNESS=.7;
 SPECULAR=.4;
 if(flag<.5){
  ROUGHNESS=.5;
  SPECULAR=.25;
  BACKLIGHT=c*.8;
  // The lit crop, not the lamp, is the bright thing on a real grow rack.
  if(flag>.1) EMISSION=c*vec3(1.25,1.05,1.1)*1.15+vec3(.02,.004,.015);
  EMISSION+=c*vec3(1.,.75,.45)*wash*.5;
 } else if(flag<1.5){
  ROUGHNESS=.28;
  BACKLIGHT=c*.25;
 } else if(flag<2.5){
  // Cast panels on the wall's own tangent: joints every 3 m, stains below them, mottled roughness.
  vec3 n=abs(wn);
  vec2 along=normalize(vec2(wn.z,-wn.x)+vec2(1e-4));
  vec2 p=n.y>.7?wp.xz:vec2(dot(wp.xz,along),wp.y);
  float fw=length(fwidth(p));
  vec4 s=texture(stone,p*.27);
  float big=texture(stone,p*.031).b;
  vec2 e=(.5-abs(fract(p/3.)-.5))*3.;
  float joint=(1.-smoothstep(.008,.025+fw,min(e.x,e.y)))*(1.-smoothstep(.06,.4,fw));
  float stain=(1.-n.y)*smoothstep(.55,.0,fract(-p.y/4.))*big;
  ALBEDO=c*(.62+.4*s.b+.35*(big-.5))*(1.-.35*stain)*(1.-.55*joint)*(.92+.16*hash(floor(p/3.)));
  ROUGHNESS=clamp(.42+.35*big+.25*(s.b-.5)+.2*joint,.2,.95);
  SPECULAR=.45;
  AO=mix(1.,s.a,.7)*(1.-.4*joint);
  EMISSION=ALBEDO*vec3(1.,.6,.3)*wash*(.25+smoothstep(.2,.95,fract(storey+.02)));
 } else if(flag<3.5){
  EMISSION=c*energy;
 } else {
  // A lit room behind glass: bright at the ceiling, darker at the sill, never quite even.
  float room=.45+1.25*height*height;
  ALBEDO=vec3(.02);
  EMISSION=c*room*(.8+.4*hash(floor(wp.xz*.7)+floor(wp.y*.25)))*2.3;
  ROUGHNESS=.08;
  SPECULAR=.7;
 }
}
