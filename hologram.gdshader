shader_type spatial;
render_mode blend_mix,unshaded,cull_disabled,depth_draw_never;
uniform bool curtain;
varying vec3 local;
#include "res://coverage.gdshaderinc"
float h21(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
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
 if(curtain){
  // An aurora hung over the road: folded light with fine rays, a bright lower hem that
  // drifts, and nothing left by the edges of the sheet.
  float x=local.x*.05,y=UV.y; // y 0 at the top
  float fold=x+.35*sin(x*1.3+TIME*.23)+.16*sin(x*3.1-TIME*.37);
  float hem=.78+.07*sin(fold*2.1+TIME*.3)+.03*sin(fold*5.7);
  float rays=vn(vec2(fold*9.,TIME*.35))*.55+vn(vec2(fold*31.,TIME*.6+4.))*.3+vn(vec2(fold*2.3,TIME*.2+9.))*.5;
  float high=clamp((hem-y)/hem,0.,1.);
  float body=smoothstep(hem+.03,hem-.03,y)*exp(-high*mix(5.5,1.6,rays));
  ALBEDO=mix(vec3(.12,1.15,1.25),vec3(1.2,.14,.85),smoothstep(.35,.95,high+.3*(rays-.6)))*(.7+.9*rays);
  ALPHA=.44*body*smoothstep(.15,1.05,rays)*smoothstep(0.,.16,UV.x)*smoothstep(1.,.84,UV.x)*smoothstep(0.,.15,y)*smoothstep(12.,45.,-VERTEX.z);
 }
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
