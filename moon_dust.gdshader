shader_type spatial;
render_mode blend_mix,depth_draw_never,cull_disabled,shadows_disabled;
// Regolith thrown by mining in vacuum: soft camera-facing grains, sunlit grey, fading with COLOR.a.
void vertex(){
 mat4 m=MODEL_MATRIX;
 float sc=length(m[0].xyz);
 MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0]*sc,INV_VIEW_MATRIX[1]*sc,INV_VIEW_MATRIX[2]*sc,m[3]);
}
void fragment(){
 float d=length(UV-.5)*2.;
 ALBEDO=vec3(.62,.6,.57);
 ROUGHNESS=1.;
 SPECULAR=0.;
 ALPHA=smoothstep(1.,.2,d)*COLOR.a*.8;
}
