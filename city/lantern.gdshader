shader_type spatial;
#include "res://coverage.gdshaderinc"
// Paper over split-bamboo hoops, lit from a bulb inside. UV.x 0 paper, 1 lacquer, 2 cord; UV.y height on the paper.
// INSTANCE_CUSTOM: hue, brightness, crest, swing phase.
varying vec4 id;
varying vec3 local;
varying vec3 outward; // from the lantern's axis, in view space
void vertex(){
 id=INSTANCE_CUSTOM;
 local=VERTEX;
 outward=mat3(MODELVIEW_MATRIX)*vec3(VERTEX.x,0.,VERTEX.z);
 float swing=TIME*(1.1+.5*id.y)+id.w*6.283;
 VERTEX.x+=VERTEX.y*(.045*sin(swing)+.05*(id.w-.5));
 VERTEX.z+=VERTEX.y*.055*sin(swing*.83+1.);
}
float hash(vec2 p){ vec3 q=fract(p.xyx*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
void fragment(){
 float h=UV.y,part=floor(UV.x+.5);
 vec3 deep=id.x<.60?vec3(.80,.065,.018):(id.x<.86?vec3(.86,.30,.06):vec3(.80,.52,.26));
 vec3 hot=id.x<.60?vec3(1.,.34,.10):(id.x<.86?vec3(1.,.62,.24):vec3(1.,.83,.58));
 if(part<.5){
  // The bulb hangs a little above the middle; paper seen edge-on passes far less of it.
  float face=max(dot(NORMAL,VIEW),0.);
  float round_face=max(dot(normalize(outward+vec3(1e-5)),VIEW),0.);
  float bulb=exp(-pow((h-.54)*2.5,2.));
  float core=pow(round_face,2.4)*bulb;
  float seen=length(fwidth(local));
  float rib=band(h*13.+.12,.24)*(1.-smoothstep(.02,.07,seen));
  float a=atan(local.z,local.x);
  float seam=band(a*1.273,.035)*(1.-smoothstep(.01,.05,seen));
  float fibre=mix(1.,.86+.28*hash(floor(vec2(a*42.,h*90.+sin(a*9.)*3.))),1.-smoothstep(.004,.014,seen));
  // A brushed crest on the two broad sides and a dark band at each end.
  vec2 m=vec2(sin(a*2.)*.36,(h-.5)*1.05);
  float r=length(m),turn=atan(m.y,m.x)+id.z*6.;
  float crest=edge_aa(abs(r-.215),.026)+edge_aa(length(vec2(r-.105,(abs(fract(turn/2.0944)-.5)-.0)*.20)),.058);
  crest*=step(.35,id.z)*step(0.,cos(a*2.)*sign(cos(a)+2.));
  float ends=1.-edge_aa(.055,h)*edge_aa(h,.945);
  float ink=clamp(max(crest,ends),0.,1.)*.86;
  vec3 light=mix(deep*(.22+.75*round_face),hot*4.2,core);
  light*=(1.-.42*rib)*(1.-.25*seam)*fibre*(.55+.75*id.y)*(.55+.45*face);
  EMISSION=light*(1.-ink);
  ALBEDO=mix(deep*.35,vec3(.02),ink);
  ROUGHNESS=.8;
 }else if(part<1.5){
  ALBEDO=vec3(.018,.014,.013);
  ROUGHNESS=.28;
  CLEARCOAT=.6;
  EMISSION=deep*.05;
 }else{
  float strand=.7+.3*sin(atan(local.z,local.x)*22.);
  ALBEDO=vec3(.30,.03,.02)*strand;
  ROUGHNESS=.9;
  EMISSION=deep*.10*strand;
 }
}
