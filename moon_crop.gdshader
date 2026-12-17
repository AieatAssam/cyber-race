shader_type spatial;
render_mode cull_disabled;
// moon_farm.glb crops, racks, stands and hab towers. COLOR is the vertex colour; UV.x is the part flag
// (0 foliage, 1 fruit or bloom, 2 structure, 3 emissive, 4 window), UV.y the sway weight from the root.
uniform float energy=4.;
uniform float night=0.;
uniform float sat=1.;
varying float flag;
void vertex(){
 flag=UV.x;
 float sw=UV.y*UV.y;
 if(sw>0.){
  vec3 w=(MODEL_MATRIX*vec4(0.,0.,0.,1.)).xyz;
  float t=TIME*1.1+w.x*.13+w.z*.09;
  float a=sw*(.035+.02*sin(t*2.7));
  VERTEX.x+=sin(t)*a;
  VERTEX.z+=cos(t*.83)*a*.6;
 }
}
void fragment(){
 vec3 c=COLOR.rgb;
 float l=dot(c,vec3(.3,.59,.11));
 if(flag<1.5) c=max(mix(vec3(l),c,sat),0.);
 ALBEDO=c;
 ROUGHNESS=.7;
 SPECULAR=.4;
 if(flag<.5){
  ROUGHNESS=.55;
  BACKLIGHT=c*.7;
 } else if(flag<1.5){
  ROUGHNESS=.28;
  SPECULAR=.6;
  BACKLIGHT=c*.25;
 } else if(flag>2.5 && flag<3.5){
  EMISSION=c*energy;
 } else if(flag>3.5){
  // Windows: warm room light at night, a dark sky-tinted glazing by day.
  ALBEDO=mix(c*.25+vec3(.08,.1,.12),c*.4,night);
  EMISSION=c*night*2.2;
  ROUGHNESS=.08;
  METALLIC=.4*(1.-night);
 }
}
