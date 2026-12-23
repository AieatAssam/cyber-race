shader_type spatial;
// Opaque rock and bark from flora.glb: scanned albedo times the baked vertex
// colour. A world-space field varies tone from one instance to the next and
// roughness follows the scan. Above the snowline, snow settles on whatever faces the sky.
uniform sampler2D albedo_tex:source_color,filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex:hint_normal,filter_linear_mipmap_anisotropic;
uniform sampler2D macro:repeat_enable,filter_linear_mipmap;
uniform float snowline=440.;
uniform float lift=1.;
uniform float rough=.88;
uniform float bump=1.;
uniform bool bark=false; // trees: sways with its foliage
uniform float alpine=0.; // rock only: high ground weathers to cold grey
uniform float sand=0.; // canyon crags: the sandstone of terrain.gdshader
uniform vec4 wet_top[8];
uniform vec4 wet_bot[8];
uniform int wet_count=0;
// Spray-soaked rock beside each fall: 1 on the sheet's line, 0 a fall-width away.
float soak(vec3 p){
 float w=0.;
 for(int i=0;i<wet_count;i++){
  vec3 a=wet_top[i].xyz,b=wet_bot[i].xyz,ab=b-a;
  float t=clamp(dot(p-a,ab)/dot(ab,ab),0.,1.);
  vec3 v=p-a-ab*t;
  // The wall stands well proud of the straight line in places, so depth counts for less than distance to the side.
  float side=dot(v,normalize(vec3(ab.z,0.,-ab.x)+1e-4));
  float gap=sqrt(side*side+.1*max(dot(v,v)-side*side,0.));
  w=max(w,(1.-smoothstep(wet_top[i].w*.3,wet_top[i].w,gap))*smoothstep(a.y+1.,a.y-8.,p.y));
 }
 return w;
}
varying vec3 wpos;
varying float up;
varying vec3 tone;
#include "res://tree_lod.gdshaderinc"
void vertex(){
 tree_coverage=tree_band(MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD);
 // A batch can straddle two LOD boundaries. Collapse fully hidden instances
 // before rasterization, preserving the complementary per-pixel crossfade.
 if(tree_coverage.x>=tree_coverage.y) VERTEX=vec3(0.);
 tone=vec3(1.);
 if(bark && tree_coverage.x<tree_coverage.y){
  mat3 m=mat3(MODEL_MATRIX);
  VERTEX+=(tree_sway(MODEL_MATRIX[3].xyz,max(VERTEX.y,0.)*length(m[1]),UV2)*m)/dot(m[0],m[0]);
  tone=mix(vec3(1.),tree_tone(MODEL_MATRIX[3].xyz),.5);
 }
 wpos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 up=normalize(mat3(MODEL_MATRIX)*NORMAL).y;
}
void fragment(){
 if(tree_ranges.w>0. && hidden_tree_pixel(FRAGCOORD.xy)) discard;
 vec3 t=texture(albedo_tex,UV).rgb;
 float mv=texture(macro,wpos.xz*.011+wpos.y*.007).r;
 vec3 c=t*COLOR.rgb*tone*lift*mix(vec3(.78,.8,.84),vec3(1.16,1.12,1.04),mv);
 if(bark) c=mix(c,vec3(dot(c,vec3(.4))),.4); // weathered bark is grey, not red
 else c=mix(c,vec3(dot(c,vec3(.36)))*vec3(1.05,.98,.9),.6); // lichen and iron stain, never ochre
 c=mix(c,dot(c,vec3(.4))*vec3(1.5,.92,.6),sand);
 c=mix(c,vec3(dot(c,vec3(.36)))*vec3(.93,.97,1.05),alpine*(1.-sand)*smoothstep(300.,420.,wpos.y));
 float cap=smoothstep(.62,.86,up+(t.g-.3)*.3+(mv-.5)*.3)*smoothstep(snowline-30.,snowline+10.,wpos.y);
 float sk=soak(wpos)*(1.-cap);
 ALBEDO=mix(c,vec3(.88,.92,.98),cap)*mix(1.,.45,sk);
 NORMAL_MAP=texture(normal_tex,UV).rgb;
 NORMAL_MAP_DEPTH=bump*(1.-.8*cap);
 // Pale, dry faces scatter; dark crevices and lichen hold a little sheen.
 ROUGHNESS=mix(mix(clamp(rough+(dot(t,vec3(.33))-.3)*.35,.55,1.),.5,cap),.25,sk);
 SPECULAR=.3;
}
