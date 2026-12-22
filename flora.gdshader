shader_type spatial;
render_mode cull_disabled,alpha_to_coverage;
// Leaf and blade cards from flora.glb: alpha cutout, sun transmission and wind.
// Trees (tree=true) carry UV2 = wind and crown occlusion in COLOR; low plants sway from the root.
uniform sampler2D albedo_tex:source_color,filter_linear_mipmap;
uniform sampler2D normal_tex:hint_normal,filter_linear_mipmap;
uniform vec4 tint:source_color=vec4(1.);
uniform bool tree=false;
uniform float tall=1.;  // plant height in model units
uniform float sway=.1;  // tip travel in metres
uniform float cut=.42;
uniform float ground_fade=0.; // meadow patches: blend to the terrain's lawn colour with distance
uniform vec3 ground:source_color=vec3(.24,.33,.12);
varying vec3 tone;
varying float shell;
varying float snow; // lies on trees above the snowline
#include "res://tree_lod.gdshaderinc"
void vertex(){
 tree_coverage=tree_band(MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD);
 // A batch can straddle two LOD boundaries. Collapse fully hidden instances
 // before rasterization, preserving the complementary per-pixel crossfade.
 if(tree_coverage.x>=tree_coverage.y) VERTEX=vec3(0.);
 vec3 root=MODEL_MATRIX[3].xyz;
 // World push into model space: the transpose serves a uniformly scaled rotation.
 mat3 m=mat3(MODEL_MATRIX);
 vec3 push;
 float flutter=sin(TIME*6.+dot(VERTEX,vec3(3.1,2.3,4.7)));
 if(tree){
  tone=tree_tone(root);
  push=tree_sway(root,VERTEX.y*length(m[1]),UV2)+vec3(.8,.4,.6)*flutter*.02*UV2.x;
 }else{
  tone=mix(vec3(1.),tree_tone(root),.6);
  float h=clamp(VERTEX.y/tall,0.,1.);
  // The sward gets shorter with distance and melts into the lawn colour instead of ending in tufts.
  if(ground_fade>0.) VERTEX.y*=mix(1.,.3,smoothstep(18.,66.,length(root-CAMERA_POSITION_WORLD)));
  float gust=sin(TIME*1.3+root.x*.11+root.z*.07)+.5*sin(TIME*2.9+root.x*.31+VERTEX.y*.4);
  push=vec3(.8,0.,.6)*(gust*h*h+flutter*.12*h)*sway;
 }
 if(tree_coverage.x<tree_coverage.y) VERTEX+=(push*m)/dot(m[0],m[0]);
 // Low plants stand in each other's shade and pass less light through.
 snow=tree?smoothstep(425.,470.,root.y)*smoothstep(-.1,.6,normalize(MODEL_NORMAL_MATRIX*NORMAL).y):0.;
 shell=clamp(dot(COLOR.rgb,vec3(.38)),0.,1.)*(tree?1.:.6);
}
void fragment(){
 if(tree_ranges.w>0. && hidden_tree_pixel(FRAGCOORD.xy)) discard;
 vec4 c=texture(albedo_tex,UV,-.8)*tint; // sharper needles; the temporal filter settles them
 c.rgb*=COLOR.rgb*tone;
 c.rgb=mix(c.rgb,ground,ground_fade*smoothstep(12.,60.,length(VERTEX)));
 c.rgb=mix(vec3(dot(c.rgb,vec3(.3,.5,.2))),c.rgb,tree?.86:.78);
 vec3 bump=texture(normal_tex,UV).rgb;
 c.rgb=mix(c.rgb,vec3(.78,.84,.92),snow*smoothstep(.35,.75,shell+bump.y-.5)*.8);
 ALBEDO=c.rgb;
 // Averaged mips thin a cutout. Give back only what each mip lost, so twigs stay twigs.
 ALPHA=clamp(c.a*(1.+.13*max(textureQueryLod(albedo_tex,UV).x-.8,0.)),0.,1.);
 ALPHA_SCISSOR_THRESHOLD=cut;
 ALPHA_ANTIALIASING_EDGE=.3;
 ALPHA_TEXTURE_COORDINATE=UV*vec2(textureSize(albedo_tex,0));
 NORMAL_MAP=bump;
 // The cards carry bent normals: undo the engine's back-face flip so both sides shade alike.
 if(!FRONT_FACING) NORMAL=-NORMAL;
 ROUGHNESS=.7;
 SPECULAR=.03;
}
void light(){ DIFFUSE_LIGHT+=leaf_light(NORMAL,VIEW,LIGHT,ATTENUATION,shell)*LIGHT_COLOR; }
