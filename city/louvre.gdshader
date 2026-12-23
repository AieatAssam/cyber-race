shader_type spatial;
render_mode cull_disabled;
#include "res://coverage.gdshaderinc"
// Aluminium light louvres. UV.x 0 blade, 1 lens on the leading edge, 2 tray behind; UV.y 0 back .. 1 front.
varying vec3 wp;
varying float swell;
varying vec3 local;
vec3 tint(vec3 p){
 float slow=.5+.5*sin(p.z*.034+p.y*.05+TIME*.35);
 vec3 c=mix(vec3(.01,.34,1.05),vec3(1.05,.04,.40),smoothstep(.25,.75,slow));
 float run=.5+.5*sin(p.z*.11+p.y*.38+TIME*2.6);
 return c*(.30+1.9*run*run);
}
void vertex(){
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 local=VERTEX;
 // Each blade reaches out by its own amount, so the wall rolls in relief.
 float reach=.5+.5*sin(wp.z*.17+wp.y*.525+TIME*.5);
 swell=reach;
 if(UV.x<1.5) VERTEX.x-=UV.y*reach*.75;
}
void fragment(){
 float part=floor(UV.x+.5);
 vec3 lamp=tint(wp);
 // Blades closer together than a few pixels blend into one even glow instead of a moire. The mirror's small view is stretched to full size, so there it happens sooner.
 float far=smoothstep(.10,.26,-VERTEX.z*2./(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]))*max(1.,1080./VIEWPORT_SIZE.y));
 vec3 mean=lamp*.42;
 if(part>.5 && part<1.5){
  // 25 mm pixels behind a diffuser, joints every metre.
  float joint=1.-.7*band(wp.z+.01,.02);
  float dots=mix(.75+.5*band(local.z*20.,.6),1.05,smoothstep(.01,.04,fwidth(local.z)));
  ALBEDO=vec3(.02);
  EMISSION=mix(lamp*2.6*joint*dots,mean,far);
  ROUGHNESS=.4;
 }else if(part<.5){
  ALBEDO=vec3(.30,.32,.35)*(.85+.2*sin(wp.z*1.7+wp.y*9.));
  METALLIC=.75;
  ROUGHNESS=.38;
  AO=mix(.25,1.,UV.y);
  // The lens washes back over its own blade and the one above.
  EMISSION=mix(lamp*ALBEDO*(.22+1.6*pow(UV.y,4.)),mean,far);
 }else{
  float dist=abs(fract(local.y*2.5)-.5);
  ALBEDO=vec3(.028,.031,.038);
  ROUGHNESS=.7;
  AO=.4;
  EMISSION=mix(lamp*.05*(1.-dist),mean,far);
 }
}
