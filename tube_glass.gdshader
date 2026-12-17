shader_type spatial;
render_mode cull_disabled,depth_draw_never,shadows_disabled;
// The tube: thick water-side glass. Refracts the screen behind it with a slight chromatic
// fringe and a slow wobble; lit specular and fresnel reflection pick up the tube lights.
uniform sampler2D screen:hint_screen_texture,filter_linear;
uniform vec3 tint:source_color=vec3(.82,.97,1.);
void fragment(){
 float fr=pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),4.);
 vec2 w=vec2(sin(UV.y*20.+TIME*.9)+sin(UV.x*9.-TIME*.6),cos(UV.x*16.+TIME*.7))*.0005;
 vec2 o=NORMAL.xy*.006*(1.+fr*2.)+w;
 vec3 c=texture(screen,SCREEN_UV+o).rgb;
 c.r=texture(screen,SCREEN_UV+o*1.08).r;
 ALBEDO=vec3(0.);
 EMISSION=c*tint*(1.-fr*.6);
 ROUGHNESS=.04;
 SPECULAR=.9;
 METALLIC=.0;
 ALPHA=.72;
}
