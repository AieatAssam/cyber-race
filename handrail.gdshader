shader_type spatial;
// Barrier metal. The handrail along the glass keeps at least a pixel and a half of width, so it never breaks into dashes.
uniform sampler2D albedo_tex:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D normal_tex:hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D orm_tex:filter_linear_mipmap_anisotropic,repeat_enable;
const vec2 AXIS=vec2(-.71,1.74);
const float RADIUS=.028;
void vertex(){
 vec2 off=VERTEX.xy-AXIS;
 if(abs(VERTEX.z)>1.9 && length(off)<RADIUS*1.2){
  float pixel=-2.*(MODELVIEW_MATRIX*vec4(VERTEX,1.)).z/max(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]),1.);
  VERTEX.xy=AXIS+off*clamp(pixel*.75/RADIUS,1.6,6.);
 }
}
void fragment(){
 vec3 orm=texture(orm_tex,UV).rgb;
 ALBEDO=texture(albedo_tex,UV).rgb;
 NORMAL_MAP=texture(normal_tex,UV).rgb;
 AO=orm.r;
 ROUGHNESS=orm.g;
 METALLIC=orm.b;
}
