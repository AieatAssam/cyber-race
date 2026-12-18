shader_type spatial;
render_mode blend_add,unshaded,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
// Headlight beam seen in the water haze: brightest along the axis near the lamp, soft at
// the cone's edge (view-facing), fading with length and where it meets geometry.
uniform float strength=0.;
uniform vec3 col:source_color=vec3(.6,.9,1.);
uniform sampler2D depth:hint_depth_texture,filter_nearest;
void fragment(){
 float along=UV.y;
 float edge=pow(abs(dot(NORMAL,VIEW)),3.);
 float d=texture(depth,SCREEN_UV).r;
 vec4 v=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,d,1.);
 float scene=-v.z/v.w;
 float soft=clamp((scene+VERTEX.z)/4.,0.,1.);
 // Seen down its own axis (chase and cockpit views) the cone would pile up into a glow at
 // the vanishing point: show it only side-on.
 vec3 ax=normalize((VIEW_MATRIX*vec4(MODEL_MATRIX[1].xyz,0.)).xyz);
 float side_on=1.-smoothstep(.55,.85,abs(ax.z));
 ALBEDO=col*strength*side_on*edge*smoothstep(0.,.06,along)*pow(1.-along,1.6)*soft;
}
