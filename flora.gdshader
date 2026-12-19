shader_type spatial;
render_mode cull_disabled,alpha_to_coverage;
// Leaf and blade cards from flora.glb: alpha-to-coverage cutout, sun
// transmission and wind that grows with height above the plant's root.
uniform sampler2D albedo_tex:source_color,filter_linear_mipmap;
uniform sampler2D normal_tex:hint_normal,filter_linear_mipmap;
uniform vec4 tint:source_color=vec4(1.);
uniform float tall=1.;  // plant height in model units
uniform float sway=.1;  // tip travel in metres
uniform float cut=.42;
uniform bool card=false; // tree impostor: trunk baked in, UV.y runs root to tip
uniform float ground_fade=0.; // meadow patches: blend to the terrain's lawn colour with distance
uniform vec3 ground:source_color=vec3(.24,.33,.12);
#include "res://tree_lod.gdshaderinc"
void vertex(){
 tree_coverage=tree_band(MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD);
 // A batch can straddle two LOD boundaries. Collapse fully hidden instances
 // before rasterization, preserving the complementary per-pixel crossfade.
 if(tree_coverage.x>=tree_coverage.y) VERTEX=vec3(0.);
 vec3 root=MODEL_MATRIX[3].xyz;
 float h=clamp(VERTEX.y/tall,0.,1.);
 float gust=sin(TIME*1.3+root.x*.11+root.z*.07)+.5*sin(TIME*2.9+root.x*.31+VERTEX.y*.4);
 float flutter=card?0.:sin(TIME*6.+dot(VERTEX,vec3(3.1,2.3,4.7)))*.12;
 // A card bends only above the bole, so its baked trunk never shears.
 if(card) h=smoothstep(.3,1.,h);
 vec2 push=vec2(.8,.6)*(gust*h*h+flutter*h)*sway;
 // World push into model space: the transpose serves a uniformly scaled rotation.
 mat3 m=mat3(MODEL_MATRIX);
 if(tree_coverage.x<tree_coverage.y) VERTEX.xz+=((vec3(push.x,0.,push.y)*m)/dot(m[0],m[0])).xz;
}
void fragment(){
 if(tree_ranges.w>0. && hidden_tree_pixel(FRAGCOORD.xy)) discard;
 vec4 c=texture(albedo_tex,UV)*tint;
 c.rgb*=COLOR.rgb;
 c.rgb=mix(c.rgb,ground,ground_fade*smoothstep(25.,75.,length(VERTEX)));
 ALBEDO=c.rgb;
 // Mipped cutouts thin out with distance; keep the crown's coverage.
 float keep=mix(1.,2.2,smoothstep(12.,90.,length(VERTEX)));
 ALPHA=clamp(c.a*keep,0.,1.);
 ALPHA_SCISSOR_THRESHOLD=cut;
 ALPHA_ANTIALIASING_EDGE=.3;
 ALPHA_TEXTURE_COORDINATE=UV*vec2(textureSize(albedo_tex,0));
 NORMAL_MAP=texture(normal_tex,UV).rgb;
 // The cards carry bent normals: undo the engine's back-face flip so both sides shade alike.
 if(!FRONT_FACING) NORMAL=-NORMAL;
 ROUGHNESS=.7;
 SPECULAR=.03;
 // Impostors stand far off in haze: little transmission, or they glow orange against a low sun.
 BACKLIGHT=c.rgb*vec3(.9,1.1,.45)*(card?.2:1.);
}
