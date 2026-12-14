shader_type spatial;
render_mode cull_disabled;
uniform sampler2D screen : hint_screen_texture,filter_linear;
uniform float refract_strength;
#include "res://coverage.gdshaderinc"
void fragment(){
 float edge=abs(UV.x);
 float joint=band(UV.y*.25,.0325);
 float rail=band(-edge/3.4,.07);
 ALBEDO=vec3(.042,.16,.25);
 METALLIC=.51;
 ROUGHNESS=.09;
 EMISSION=vec3(.02,.58,.96)*(rail+joint*.54);
 EMISSION+=texture(screen,SCREEN_UV+NORMAL.xy*.014).rgb*.35*refract_strength;
 ALPHA=.085+.74*max(joint,rail)+.085*pow(1.-abs(dot(NORMAL,VIEW)),3.);
}
