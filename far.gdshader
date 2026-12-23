shader_type spatial;
render_mode skip_vertex_transform;
// Landmarks beyond the reserve: a plain textured surface with far_depth's depth and haze.
uniform sampler2D albedo_tex:source_color,filter_linear_mipmap_anisotropic,hint_default_white;
uniform sampler2D normal_tex:hint_normal,filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex:filter_linear_mipmap_anisotropic,hint_default_white;
uniform vec3 albedo:source_color=vec3(1.);
uniform float roughness=1.;
uniform float metallic=0.;
uniform vec3 emission:source_color=vec3(0.);
uniform float energy=1.;
uniform bool blink=false; // aircraft-warning beacon, as BLINK_SHADER
uniform float thread=0.; // radius of a cable along local Y, kept wide enough to stay unbroken
varying float beat;
varying float thin;
#include "res://far_depth.gdshaderinc"
void vertex(){
 vec3 view=(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
 thin=1.;
 if(thread>0.){
  float pixel=-2.*view.z/max(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]),1.);
  float wide=max(1.,pixel*.8/(thread*length(MODEL_MATRIX[0].xyz)));
  VERTEX.xz*=wide;
  thin=1./sqrt(wide);
  view=(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
 }
 POSITION=far_clip(PROJECTION_MATRIX,view,0.);
 VERTEX=far_haze(view,950.);
 NORMAL=normalize((MODELVIEW_MATRIX*vec4(NORMAL,0.)).xyz);
 TANGENT=normalize((MODELVIEW_MATRIX*vec4(TANGENT,0.)).xyz);
 BINORMAL=normalize((MODELVIEW_MATRIX*vec4(BINORMAL,0.)).xyz);
 beat=fract(MODEL_MATRIX[3].x*.0137+MODEL_MATRIX[3].z*.0071);
}
void fragment(){
 vec3 orm=texture(orm_tex,UV).rgb;
 ALBEDO=texture(albedo_tex,UV).rgb*albedo;
 NORMAL_MAP=texture(normal_tex,UV).rgb;
 AO=orm.r;
 ROUGHNESS=orm.g*roughness;
 METALLIC=orm.b*metallic;
 EMISSION=emission*energy*thin*(blink?mix(.02,1.,step(.6,fract(TIME*.75+beat))):1.);
}
