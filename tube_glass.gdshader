shader_type spatial;
render_mode cull_disabled,depth_draw_never,shadows_disabled;
// The tube: thick water-side glass. Refracts the screen behind it with a slight chromatic
// fringe and a slow wobble; lit specular and fresnel reflection pick up the tube lights.
uniform sampler2D screen:hint_screen_texture,filter_linear;
uniform vec3 tint:source_color=vec3(.82,.97,1.);
uniform float optics=1.;
void fragment(){
 float fr=pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),4.);
 vec2 w=vec2(sin(UV.y*20.+TIME*.9)+sin(UV.x*9.-TIME*.6),cos(UV.x*16.+TIME*.7))*.0005;
 vec3 n=faceforward(normalize(NORMAL),-VIEW,normalize(NORMAL));
 vec3 transmitted=refract(-VIEW,n,1./1.48);
 vec2 o=(transmitted.xy+VIEW.xy)*(.012+.016*fr)+w;
 o*=optics*smoothstep(0.,.04,min(min(SCREEN_UV.x,SCREEN_UV.y),min(1.-SCREEN_UV.x,1.-SCREEN_UV.y)));
 vec3 c=texture(screen,SCREEN_UV+o).rgb;
 if(optics>0.){
  c.r=texture(screen,SCREEN_UV+o*1.055).r;
  c.b=texture(screen,SCREEN_UV+o*.945).b;
 }
 ALBEDO=vec3(0.);
 EMISSION=c*tint*(1.-fr*.6);
 ROUGHNESS=.04;
 SPECULAR=.9;
 METALLIC=.0;
 ALPHA=.72;
}
