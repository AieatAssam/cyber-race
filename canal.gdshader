shader_type spatial;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 vec2 p=world.xz;
 float waves=sin(dot(p,vec2(2.,.7))+TIME*2.)*.043+sin(p.y*4.-TIME)*.031;
 waves*=1.-smoothstep(.2,1.,length(fwidth(p)));
 NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*vec3(waves,0.,waves*.55));
 ALBEDO=vec3(.012,.13,.18);
 EMISSION=vec3(.006,.063,.08);
 ROUGHNESS=.15;
 METALLIC=.62;
}
