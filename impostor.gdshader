shader_type spatial;
render_mode cull_disabled,alpha_to_coverage;
// Distant tree: one quad that turns about the trunk to face the eye and shows the hero tree from the
// nearest of four rendered sides (flora.py impostors), mirrored from behind. UV2 = step to the next view, left edge.
uniform sampler2D albedo_tex:source_color,filter_linear_mipmap;
uniform sampler2D normal_tex:hint_normal,filter_linear_mipmap;
uniform float lift=1.35; // the baked sky light is dimmer than the sunlit crowns it stands for
uniform float cut=.42;
varying vec3 tone;
varying float snow;
varying flat float turn; // bearing of the eye in eighths of a turn
varying flat vec2 strip; // step to the next view, left edge of the first
#include "res://tree_lod.gdshaderinc"
void vertex(){
 vec3 root=MODEL_MATRIX[3].xyz;
 mat3 m=mat3(MODEL_MATRIX);
 float sc=length(m[1]);
 tree_coverage=tree_band(root,CAMERA_POSITION_WORLD);
 // An orthographic view is the sun's shadow map: turn to the sun, and stand behind the crown so it never shades itself.
 bool sun=PROJECTION_MATRIX[3][3]>.5;
 vec3 d=sun?INV_VIEW_MATRIX[2].xyz:CAMERA_POSITION_WORLD-root;
 d=normalize(vec3(d.x,0.,d.z)+vec3(1e-5,0.,0.));
 vec3 side=vec3(d.z,0.,-d.x);
 vec3 o=d*m;
 turn=fract(atan(o.x,o.z)/6.2831853+1.)*8.;
 float r=abs(VERTEX.x)*sc, up=VERTEX.y*sc;
 vec3 p=root+side*VERTEX.x*sc+vec3(0.,up,0.)-(sun?d*r*.7:vec3(0.))+tree_sway(root,up,vec2(0.));
 if(tree_coverage.x>=tree_coverage.y) p=root;
 VERTEX=(inverse(MODEL_MATRIX)*vec4(p,1.)).xyz;
 // Tangent frame of the card itself: the normal map holds the crown's camera-space normals.
 NORMAL=normalize(d*m); TANGENT=normalize(side*m); BINORMAL=normalize(vec3(0.,1.,0.)*m);
 tone=tree_tone(root);
 snow=smoothstep(425.,470.,root.y);
 strip=vec2(UV2.x,1.-UV2.y);
}
void fragment(){
 if(tree_ranges.w>0. && hidden_tree_pixel(FRAGCOORD.xy)) discard;
 float noise=fract(52.982*fract(dot(floor(FRAGCOORD.xy)+7.,vec2(.06711056,.00583715))));
 float k=floor(turn)+step(noise,smoothstep(.38,.62,fract(turn)));
 bool behind=mod(k,8.)>3.5;
 ivec2 size=textureSize(albedo_tex,0);
 // Seen from behind a view is its own mirror image. A 6 px gutter parts the views.
 vec2 uv=UV;
 if(behind) uv.x=2.*strip.y+strip.x-6./float(size.x)-uv.x;
 uv.x+=mod(k,4.)*strip.x;
 vec2 dx=dFdx(UV),dy=dFdy(UV);
 vec4 c=textureGrad(albedo_tex,uv,dx,dy);
 c.rgb=mix(c.rgb,vec3(dot(c.rgb,vec3(.4))),.45*smoothstep(0.,.3,c.r/max(c.g,.001)-1.)); // bark, as in rock.gdshader
 c.rgb=mix(vec3(dot(c.rgb,vec3(.3,.5,.2))),c.rgb,.86);
 ALBEDO=min(c.rgb*lift,vec3(1.))*tone;
 float mip=log2(max(length(dx),length(dy))*float(size.x)+1.);
 ALPHA=clamp(c.a*(1.+.13*mip),0.,1.);
 ALPHA_SCISSOR_THRESHOLD=cut;
 ALPHA_ANTIALIASING_EDGE=.3;
 ALPHA_TEXTURE_COORDINATE=uv*vec2(size);
 vec3 n=textureGrad(normal_tex,uv,dx,dy).xyz*2.-1.;
 ALBEDO=mix(ALBEDO,vec3(.78,.84,.92),snow*smoothstep(.05,.6,n.y)*.7);
 NORMAL=normalize(TANGENT*(behind?-n.x:n.x)+BINORMAL*n.y+NORMAL*max(n.z,.15));
 ROUGHNESS=.8;
 SPECULAR=.03;
}
void light(){ DIFFUSE_LIGHT+=leaf_light(NORMAL,VIEW,LIGHT,ATTENUATION,.8)*LIGHT_COLOR; }
