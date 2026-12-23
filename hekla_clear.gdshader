shader_type spatial;
render_mode cull_disabled,depth_draw_never,shadows_disabled;
// Clear ice: bridges, icicles, frozen falls. Refracts the screen behind it with a slight chromatic
// fringe; what little colour it has comes from the length of ice looked through, and the rims catch light.
uniform sampler2D screen:hint_screen_texture,filter_linear;
uniform vec3 tint:source_color=vec3(.62,.86,.96);
uniform vec3 glow:source_color=vec3(.22,.62,.86);
uniform float optics=1.;
varying float down;
void vertex(){down=-VERTEX.y;}
void fragment(){
 vec3 n=faceforward(normalize(NORMAL),-VIEW,normalize(NORMAL));
 // Growth rings: melt runs down and freezes in shallow waves.
 n=normalize(n+vec3(0.,.16*sin(down*9.+2.*sin(down*2.3)),0.));
 float nv=clamp(dot(n,VIEW),0.,1.);
 float fr=pow(1.-nv,3.);
 vec2 o=(refract(-VIEW,n,1./1.31).xy+VIEW.xy)*.05*optics;
 vec3 c=texture(screen,SCREEN_UV+o).rgb;
 if(optics>0.){
  c.r=texture(screen,SCREEN_UV+o*1.12).r;
  c.b=texture(screen,SCREEN_UV+o*.9).b;
 }
 // Milky core of trapped air, thinning towards the tip.
 float core=smoothstep(.62,.98,nv)*.35;
 NORMAL=n;
 ALBEDO=vec3(.55,.70,.78)*(core+fr*.5);
 EMISSION=c*mix(tint,vec3(1.),fr*.5)*(1.-core*.6)*(1.-.35*fr)+glow*(.012+.10*fr);
 ROUGHNESS=.07;
 SPECULAR=.9;
 ALPHA=.95;
}
