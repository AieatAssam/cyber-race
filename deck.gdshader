shader_type spatial;
render_mode cull_disabled;
void fragment(){
 float edge=abs(UV.x);
 float joint=step(mod(UV.y,4.),.13);
 float rail=step(.93,fract(edge/3.4));
 ALBEDO=vec3(.042,.16,.25);
 METALLIC=.51;
 ROUGHNESS=.09;
 EMISSION=vec3(.02,.58,.96)*(rail+joint*.54);
 ALPHA=.085+.74*max(joint,rail)+.085*pow(1.-abs(dot(NORMAL,VIEW)),3.);
}
