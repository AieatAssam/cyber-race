shader_type spatial;
// Bioluminescent life: albedo from the kit colour, a pulsing glow that travels along the
// instance (UV.y) in cyan or magenta picked by the instance position. Kelp also sways.
uniform vec4 base:source_color=vec4(.2,.25,.3,1.);
uniform sampler2D tex:source_color,filter_linear_mipmap,repeat_enable;
uniform bool use_tex=false;
uniform bool sway=false;
uniform float glow=1.;
uniform bool cut=false;
varying float seed;
void vertex(){
 seed=fract(sin(dot(MODEL_MATRIX[3].xz,vec2(12.9898,78.233)))*43758.5453);
 if(sway){float h=max(VERTEX.y,0.);
  VERTEX.x+=sin(TIME*.9+seed*6.28+h*.15)*h*.05;
  VERTEX.z+=cos(TIME*.7+seed*5.+h*.11)*h*.035;}
}
void fragment(){
 vec4 a=use_tex?texture(tex,UV)*base:base;
 if(cut&&a.a<.45)discard;
 ALBEDO=a.rgb;
 ROUGHNESS=.6;
 vec3 hue=seed<.5?vec3(.1,1.,.95):vec3(1.,.2,.85);
 float pulse=.55+.45*sin(TIME*1.6+seed*12.+UV.y*5.);
 EMISSION=hue*glow*pulse*(cut?a.g*.6:1.);
 BACKLIGHT=vec3(.1,.25,.1)*float(sway);
}
