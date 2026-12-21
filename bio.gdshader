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
varying vec3 at;
// Polyps: distance to the nearest of a jittered lattice of points on the surface.
vec3 h33(vec3 p){p=vec3(dot(p,vec3(127.1,311.7,74.7)),dot(p,vec3(269.5,183.3,246.1)),dot(p,vec3(113.5,271.9,124.6)));return fract(sin(p)*43758.5453);}
float polyp(vec3 p){
 vec3 i=floor(p-.5);float d=1.;
 for(int k=0;k<8;k++){vec3 c=i+vec3(float(k&1),float((k>>1)&1),float(k>>2));d=min(d,length(p-c-.25-.5*h33(c)));}
 return d;
}
void vertex(){
 at=VERTEX;
 seed=fract(sin(dot(MODEL_MATRIX[3].xz,vec2(12.9898,78.233)))*43758.5453);
 if(sway){float h=max(VERTEX.y,0.);
  VERTEX.x+=sin(TIME*.9+seed*6.28+h*.15)*h*.05;
  VERTEX.z+=cos(TIME*.7+seed*5.+h*.11)*h*.035;}
}
void fragment(){
 vec4 a=use_tex?texture(tex,UV)*base:base;
 if(cut&&a.a<.45)discard;
 float far=smoothstep(.25,1.1,length(fwidth(at))*5.);
 float cell=cut||use_tex?.5:mix(polyp(at*5.),.42,far);
 float tip=smoothstep(.34,.1,cell);
 // Coral is dull tissue between polyps; the light sits in their tips and along the silhouette.
 ALBEDO=a.rgb*(cut||use_tex?1.:mix(.35,1.15,smoothstep(.6,.2,cell))*(.75+.5*fract(seed*7.3)));
 ROUGHNESS=.6;
 float skin=cut||use_tex||glow>4.?1.:.05+.95*tip+.22*pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
 vec3 hue=seed<.5?vec3(.1,1.,.95):vec3(1.,.2,.85);
 float pulse=.55+.45*sin(TIME*1.6+seed*12.+UV.y*5.);
 // Kelp keeps its own olive and gold with a cool edge of plankton light; only its bladders pulse.
 EMISSION=cut?(a.rgb*2.4+vec3(.02,.12,.09)*a.g*pulse)*glow:hue*glow*pulse*skin;
 BACKLIGHT=vec3(.1,.25,.1)*float(sway);
}
