shader_type spatial;
render_mode blend_add,unshaded,cull_disabled,depth_draw_never;
uniform vec4 tint:source_color;
void vertex(){
 MODELVIEW_MATRIX=mat4(vec4(1.,0.,0.,0.),vec4(0.,1.,0.,0.),vec4(0.,0.,1.,0.),MODELVIEW_MATRIX[3]);
}
void fragment(){
 float r=length(UV-.5)*2.;
 ALBEDO=tint.rgb*(1.35*exp(-r*r*188.)+.38*exp(-5.6*r));
 ALPHA=1.-smoothstep(.5,1.,r);
}
