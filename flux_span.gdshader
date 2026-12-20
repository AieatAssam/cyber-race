shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled;
uniform vec4 base:source_color;
uniform vec4 tip:source_color;
uniform float motion=1.;
void fragment(){
 float x=abs(UV.x);
 float t=TIME*motion;
 float wave=.5+.5*cos(UV.y*8.-t*3.);
 vec3 hue=mix(base.rgb,tip.rgb,wave);
 float core=1.-smoothstep(.07,.32,x);
 float glow=(1.-x)*.48;
 if(UV2.x<.5){
  ALBEDO=hue*(core+glow)*2.8;
 }else if(UV2.x<1.5){
  ALBEDO=tip.rgb*(core+glow)*1.55;
 }else{
  float scan=.5+.5*sin(UV2.y*14.-t*4.);
  ALBEDO=hue*(.28+wave*1.2)*(glow+.62*core+.32*scan+.52*smoothstep(.84,.94,x));
 }
}
