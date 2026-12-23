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
uniform sampler2D macro:repeat_enable,filter_linear_mipmap; // the terrain's own colour fields, so the sward takes the tone of the ground it stands on
varying vec3 tone;
varying vec3 lawn;
varying float melt; // 0 blades, 1 lawn
varying float shell;
varying float snow; // lies on trees above the snowline
#include "res://tree_lod.gdshaderinc"
void vertex(){
 tree_coverage=tree_band(MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD);
 // A batch can straddle two LOD boundaries. Collapse fully hidden instances
 // before rasterization, preserving the complementary per-pixel crossfade.
 if(tree_coverage.x>=tree_coverage.y) VERTEX=vec3(0.);
 vec3 root=MODEL_MATRIX[3].xyz;
 melt=0.;
 lawn=vec3(1.);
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
  if(ground_fade>0.){
   float away=length(root-CAMERA_POSITION_WORLD);
   // As in terrain.gdshader.
   float m1=textureLod(macro,root.xz*.0019,0.).r, m2=textureLod(macro,root.xz*.0127+.37,0.).r, m3=textureLod(macro,root.xz*.071+.61,0.).r;
   lawn=mix(vec3(1.14,1.02,.7),vec3(.84,1.04,.88),m1)*mix(.7,1.16,m3)*mix(vec3(1.),vec3(1.42,1.08,.8),smoothstep(.45,.75,m2))*mix(vec3(.74,.8,.72),vec3(1.2,1.12,1.02),m1);
   // Ungrazed swathes stand waist high and go to seed; the crowns between them are cropped short.
   VERTEX.y*=mix(.55,1.55,smoothstep(.38,.66,m2*.7+m3*.3))*mix(1.,.35,smoothstep(26.,74.,away));
   // Turf thins toward its edge, so neighbours knit instead of standing as separate cushions.
   VERTEX.y*=mix(1.,.3,smoothstep(.45,1.1,length(VERTEX.xz)));
   melt=ground_fade*smoothstep(14.,58.,away);
  }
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
 vec4 c=texture(albedo_tex,UV,ground_fade>0.?-1.5:-.8)*tint; // sharper needles; the temporal filter settles them
 c.rgb*=COLOR.rgb*tone;
 if(ground_fade>0.) c.rgb=mix(c.rgb*mix(vec3(1.),lawn,.6),ground*lawn*mix(.7,1.2,UV.y),melt);
 c.rgb=mix(vec3(dot(c.rgb,vec3(.3,.5,.2))),c.rgb,tree?.86:mix(ground_fade>0.?.62:.78,1.,melt));
 vec3 bump=texture(normal_tex,UV).rgb;
 c.rgb=mix(c.rgb,vec3(.78,.84,.92),snow*smoothstep(.35,.75,shell+bump.y-.5)*.8);
 ALBEDO=c.rgb;
 // Averaged mips thin a cutout. Give back only what each mip lost, so twigs stay twigs.
 ALPHA=clamp(c.a*(1.+(ground_fade>0.?.05:.13)*max(textureQueryLod(albedo_tex,UV).x-.8,0.)),0.,1.);
 ALPHA_SCISSOR_THRESHOLD=cut;
 ALPHA_ANTIALIASING_EDGE=.3;
 ALPHA_TEXTURE_COORDINATE=UV*vec2(textureSize(albedo_tex,0));
 NORMAL_MAP=bump;
 // The cards carry bent normals: undo the engine's back-face flip so both sides shade alike.
 if(!FRONT_FACING) NORMAL=-NORMAL;
 ROUGHNESS=.7;
 SPECULAR=.03;
}
void light(){ DIFFUSE_LIGHT+=mix(leaf_light(NORMAL,VIEW,LIGHT,ATTENUATION,shell),vec3(max(dot(NORMAL,LIGHT),0.)*ATTENUATION/PI),melt)*LIGHT_COLOR; }
