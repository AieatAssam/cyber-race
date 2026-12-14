shader_type spatial;
render_mode ambient_light_disabled,cull_disabled,depth_draw_never;
uniform bool splash;
void vertex(){
 if(!splash) {
  VERTEX.x-=VERTEX.y*.28;
  VERTEX.z-=VERTEX.y*.75;
 }
}
void light(){
 float silver=LIGHT_IS_DIRECTIONAL?.095:1.35;
 DIFFUSE_LIGHT+=ALBEDO*LIGHT_COLOR*ATTENUATION*silver;
}
void fragment(){
 vec2 q=2.*UV-1.;
 float brightness=1.-smoothstep(.05,1.,abs(q.x));
 brightness*=1.-smoothstep(.03,1.,abs(q.y));
 ALBEDO=vec3(.43,.69,1.);
 ALPHA=brightness*(splash?.49:.21)*smoothstep(.75,4.,length(VERTEX))*(1.-smoothstep(22.,49.,length(VERTEX)));
}
