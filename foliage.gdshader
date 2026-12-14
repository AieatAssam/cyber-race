shader_type spatial;
render_mode cull_disabled;
varying float hue;
varying float sunward;
void vertex(){
 vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 vec3 n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
 hue=.5+.5*sin(dot(world,vec3(.82,1.6,.7))+n.z*3.2);
 sunward=.5+.5*dot(n,normalize(vec3(.4,.84,.31)));
 float gust=sin(TIME*1.74+world.x*.63+world.z*.37);
 VERTEX.xz+=vec2(.064,.038)*gust*(.4+.6*hue);
}
#include "res://lod.gdshaderinc"
void fragment(){
 if(lod_hidden(FRAGCOORD.xy,CAMERA_POSITION_WORLD))discard;
 vec3 up=mat3(VIEW_MATRIX)*vec3(0.,1.,0.);
 NORMAL=normalize((FRONT_FACING?NORMAL:-NORMAL)+.36*up);
 ALBEDO=mix(vec3(.009,.057,.048),vec3(.24,.46,.083),hue*hue)*(.47+.7*sunward);
 ROUGHNESS=.79;
 BACKLIGHT=ALBEDO*vec3(1.45,1.85,.72);
 EMISSION=ALBEDO*vec3(.24,.35,.42)*(.58+sunward);
}
