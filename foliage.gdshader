shader_type spatial;
varying vec3 p;
void vertex(){
 p=VERTEX;
 float crown=clamp(VERTEX.y*.21,0.,1.);
 VERTEX.xz+=crown*vec2(.22,.125)*sin(TIME*1.76+MODEL_MATRIX[3].x*.37+p.y*.75);
 VERTEX+=NORMAL*(sin(dot(p,vec3(16.2,11.1,2.6)))*.13*crown);
}
#include "res://lod.gdshaderinc"
void fragment(){
 if(lod_hidden(FRAGCOORD.xy,CAMERA_POSITION_WORLD))discard;
 float cluster=.5+.5*sin(dot(p,vec3(7.2,11.7,8.))+1.8*sin(p.x*14.+p.z*6.));
 float leaf=.5+.5*cos(dot(p,vec3(40.,21.,31.))+cluster*9.);
 leaf=mix(leaf,.5,smoothstep(.01,.085,length(fwidth(p))));
 cluster=mix(cluster,.5,smoothstep(.035,.27,length(fwidth(p))));
 float light=clamp(.52+.4*dot(NORMAL,mat3(VIEW_MATRIX)*vec3(.3,.8,.35))+.3*cluster,0.,1.);
 ALBEDO=mix(vec3(.007,.037,.029),vec3(.14,.36,.093),light*light)*(.6+.4*leaf);
 ROUGHNESS=.83;
 BACKLIGHT=ALBEDO*vec3(.58,.93,.32);
 NORMAL=normalize(NORMAL+.39*mat3(VIEW_MATRIX)*vec3(0.,1.,0.));
 EMISSION=ALBEDO*vec3(.48,.57,.72);
}
