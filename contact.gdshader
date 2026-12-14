shader_type spatial;
render_mode unshaded,depth_draw_never;
void fragment(){
 vec2 d=abs(UV-.5)*2.;
 float r=length(pow(d,vec2(3.)));
 ALBEDO=vec3(.004,.007,.011);
 ALPHA=.89*(1.-smoothstep(.16,.83,r));
}
