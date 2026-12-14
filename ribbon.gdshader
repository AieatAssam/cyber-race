shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never;
varying vec2 coord;
varying vec3 dye;
void vertex(){
 float t=-VERTEX.y;
 float a=INSTANCE_CUSTOM.a+TIME*1.75-t*6.;
 coord=vec2(VERTEX.x/.23,t);
 dye=INSTANCE_CUSTOM.rgb;
 VERTEX.x=5.+t*sin(a)+VERTEX.x*(1.-.55*t);
 VERTEX.z=t*cos(a*1.17);
}
void fragment(){
 float q=coord.x*coord.x;
 ALBEDO=dye;
 ALPHA=(.73*exp(-29.*q)+.23*exp(-3.*q))*(1.-smoothstep(.47,1.,coord.y));
}
