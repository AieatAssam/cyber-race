shader_type spatial;
render_mode unshaded,cull_disabled,blend_add,depth_draw_never;
uniform bool reduced;
void fragment(){
 float flash=pow(.5+.5*cos(TIME*1.84),28.);
 ALBEDO=vec3(.45,.69,1.)*(reduced?.37:.15+flash*1.54);
 ALPHA=smoothstep(245.,420.,length(VERTEX));
}
