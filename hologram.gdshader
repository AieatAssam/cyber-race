shader_type spatial;
render_mode blend_mix,unshaded,cull_disabled,depth_draw_never;
uniform bool curtain;
varying vec3 local;
#include "res://coverage.gdshaderinc"
void vertex(){
 local=VERTEX;
 if(!curtain){
  VERTEX.z+=sin(TIME*2.+VERTEX.x*.15)*(.7+abs(VERTEX.x)*.12);
  VERTEX.y+=sin(TIME*1.4+VERTEX.x*.13)*1.6+smoothstep(9.,32.,-VERTEX.x)*sin(TIME*2.+VERTEX.x*.16)*4.;
 }
}
void fragment(){
 float line=pow(.5+.5*cos(local.y*12.+TIME*4.),5.);
 line=mix(line,.246,smoothstep(.05,.46,fwidth(local.y)));
 float rim=pow(max(0.,1.-abs(dot(NORMAL,VIEW))),2.);
 ALBEDO=mix(vec3(.01,.7,1.8),vec3(1.7,.08,.93),.5+.5*sin(UV.y*13.+TIME));
 ALPHA=.12+.48*pow(.5+.5*sin(UV.x*240.+TIME+sin(UV.y*9.+TIME)),8.);
 ALPHA=mix(ALPHA,.25,smoothstep(.004,.024,fwidth(UV.x)));
 if(!curtain){
  float throat=smoothstep(-.5,4.,-local.y)*smoothstep(-8.,7.,local.x);
  float gills=pow(.5+.5*cos(atan(local.z,-local.y)*29.),6.)*throat;
  gills=mix(gills,.226*throat,smoothstep(.62,2.8,fwidth(atan(local.z,-local.y)*29.)));
  float eye=length((local.xy-vec2(12.,.52))*vec2(.77,1.));
  float mouth=abs(local.y+1.3-.015*pow(abs(local.x-11.),2.));
  float pulse=pow(.5+.5*sin(local.x*.58+TIME*2.+local.y*.3),8.);
  pulse=mix(pulse,.196,smoothstep(.5,1.7,fwidth(local.x)));
  ALBEDO=mix(vec3(.008,.054,.55),vec3(.05,2.6,3.9),rim+.12*line+.23*pulse+.28*throat+.52*gills);
  ALBEDO+=vec3(1.,.28,.58)*(1.-smoothstep(.24,.62,eye)+edge_aa(9.,local.x)*(1.-smoothstep(.04,.16,mouth)));
  ALPHA=.32+.09*line+.39*rim;
 }
}
