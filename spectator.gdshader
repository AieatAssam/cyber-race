shader_type spatial;
uniform int fabric;
varying vec3 coat;
void vertex(){
 float phase=INSTANCE_CUSTOM.a;
 float sway=sin(TIME*2.9+phase);
 float h=max(VERTEX.y,0.);
 VERTEX.x+=h*.029*sway;
 VERTEX.y+=smoothstep(.8,1.93,h)*.102*sin(phase+TIME*5.1);
 coat=INSTANCE_CUSTOM.rgb;
}
void fragment(){
 vec3 skin=mix(vec3(.22,.082,.048),vec3(.81,.48,.31),coat.b);
 ALBEDO=fabric==0?coat:(fabric==1?skin:(fabric==2?vec3(.024,.038,.081):(fabric==3?vec3(.034,.019,.022):coat.brg)));
 ROUGHNESS=fabric==4?.29:.76;
 EMISSION=ALBEDO*.19;
}
