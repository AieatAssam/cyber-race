shader_type spatial;
render_mode blend_add,unshaded,depth_draw_never,cull_disabled,shadows_disabled;
// Soft warm pool of lamplight on the ground, drawn additively.
uniform vec3 tint:source_color=vec3(1.,.72,.42);
uniform float energy=.55;
void fragment(){
 float d=length(UV-.5)*2.;
 ALBEDO=tint*energy*pow(max(1.-d,0.),2.2);
}
