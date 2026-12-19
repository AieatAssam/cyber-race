shader_type spatial;
render_mode cull_disabled,depth_draw_never,shadows_disabled;
// Clear ice: bridges, icicles, crystals, frozen falls. Refracts the screen behind it with
// a chromatic fringe, blue absorption that deepens face-on, internal glow, bright rims.
uniform sampler2D screen:hint_screen_texture,filter_linear;
uniform vec3 tint:source_color=vec3(.55,.86,1.);
uniform vec3 glow:source_color=vec3(.15,.7,1.);
uniform float inner=.35;
uniform float optics=1.;
void fragment(){
 float nv=clamp(abs(dot(NORMAL,VIEW)),0.,1.);
 float fr=pow(1.-nv,3.);
 vec3 n=faceforward(normalize(NORMAL),-VIEW,normalize(NORMAL));
 vec2 o=(refract(-VIEW,n,1./1.31).xy+VIEW.xy)*.044*optics;
 vec3 c=texture(screen,SCREEN_UV+o).rgb;
 if(optics>0.){
 c.r=texture(screen,SCREEN_UV+o*1.15).r;
 c.b=texture(screen,SCREEN_UV+o*.88).b;
 }
 float streak=.5+.5*sin(UV.y*40.+sin(UV.x*14.)*3.);
 ALBEDO=vec3(0.);
 EMISSION=c*mix(tint,vec3(1.),fr*.5)*(.8+.2*streak)+glow*(inner*(.4+.6*nv*streak)+fr*.8);
 ROUGHNESS=.05;
 SPECULAR=.95;
 ALPHA=.9;
}
