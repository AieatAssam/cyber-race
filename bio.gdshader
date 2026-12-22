shader_type spatial;
render_mode cull_disabled;
// Living reef and kelp from ocean_kit.glb. COLOR.r is baked shade. Reef: COLOR.g is where the
// polyps glow (growing tips), COLOR.b drifts it in broad patches; the tissue colour is picked by the instance
// position. Kelp (cut): COLOR.g is the sway reach in units of 3 m, so what hangs from a wall stays on it.
uniform sampler2D tex:source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D bump:hint_normal,filter_linear_mipmap,repeat_enable;
uniform float glow=1.;
uniform bool cut=false;
varying float seed;
varying vec3 life;
void vertex(){
 seed=fract(sin(dot(MODEL_MATRIX[3].xz,vec2(12.9898,78.233)))*43758.5453);
 life=COLOR.rgb;
 if(cut){float r=COLOR.g*3.;
  VERTEX.x+=sin(TIME*.9+seed*6.28+VERTEX.y*.15)*r;
  VERTEX.z+=cos(TIME*.7+seed*5.+VERTEX.y*.11)*r*.7;}
}
void fragment(){
 vec4 a=texture(tex,UV);
 if(cut){
  if(a.a<.42)discard;
  ALBEDO=a.rgb*life.r;
  EMISSION=a.rgb*life.r*glow;
  BACKLIGHT=a.rgb*vec3(1.1,1.,.5);
  ROUGHNESS=.55;
  if(!FRONT_FACING)NORMAL=-NORMAL;
 }else{
  float k=fract(seed*7.3);
  vec3 skin=k<.3?vec3(.80,.36,.30):k<.55?vec3(.74,.50,.22):k<.8?vec3(.50,.30,.62):vec3(.30,.50,.42);
  ALBEDO=mix(skin,skin.gbr*.5+skin*.7,life.b*.35)*a.rgb*life.r;
  NORMAL_MAP=texture(bump,UV).rgb;
  NORMAL_MAP_DEPTH=1.2;
  ROUGHNESS=.62;
  float tip=life.g*life.g*smoothstep(.35,.95,a.g);
  vec3 hue=seed<.5?vec3(.1,1.,.95):vec3(1.,.25,.8);
  EMISSION=hue*glow*(.7+.3*sin(TIME*1.6+seed*12.))*tip+ALBEDO*.12;
 }
}
