shader_type spatial;
render_mode cull_disabled;
varying vec3 p;
void vertex(){
 p=VERTEX;
 float crown=clamp(VERTEX.y*.21,0.,1.);
 VERTEX.xz+=crown*vec2(.22,.125)*sin(TIME*1.76+MODEL_MATRIX[3].x*.37+p.y*.75);
 VERTEX+=NORMAL*(sin(dot(p,vec3(16.2,11.1,2.6)))*.066*crown);
}
#include "res://lod.gdshaderinc"
void fragment(){
 if(lod_hidden(FRAGCOORD.xy,CAMERA_POSITION_WORLD))discard;
 vec3 f=sin(p*vec3(11.,13.,9.)+sin(p.yzx*16.));
 float cluster=.5+.5*f.x*f.y*f.z;
 float leaf=.5+.5*sin(p.y*36.+f.z*5.)*sin(p.x*34.+f.y*4.);
 leaf=mix(leaf,.5,smoothstep(.01,.085,length(fwidth(p))));
 cluster=mix(cluster,.5,smoothstep(.035,.27,length(fwidth(p))));
 float light=clamp(.52+.4*dot(NORMAL,mat3(VIEW_MATRIX)*vec3(.3,.8,.35))+.3*cluster,0.,1.);
 ALBEDO=mix(vec3(.007,.037,.029),vec3(.12,.33,.135),light*light)*(.6+.4*leaf);
 AO=.42+.58*light;
 ROUGHNESS=.83;
 BACKLIGHT=ALBEDO*vec3(.58,.93,.32);
 NORMAL=normalize(NORMAL+.39*mat3(VIEW_MATRIX)*vec3(0.,1.,0.));
 EMISSION=ALBEDO*vec3(.48,.57,.72);
}
