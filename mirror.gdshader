shader_type spatial;
render_mode unshaded, fog_disabled;
uniform sampler2D reflection : filter_linear;
void fragment(){
 ALBEDO=texture(reflection,vec2(1.-SCREEN_UV.x,SCREEN_UV.y)).rgb*vec3(.69,.85,.94)+vec3(.007,.016,.028);
}
