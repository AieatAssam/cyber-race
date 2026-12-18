shader_type spatial;
render_mode cull_disabled,depth_draw_never;
// Falling water. Sheet: UV.y runs down the fall in widths, UV2.x is 0 at the lip
// and 1 at the foot. Three layers of streaks fall at different speeds, the sheet
// tears into strands as it drops and turns to white water at the foot.
// Spray: soft billboards that rise, drift and fade; COLOR.a carries their life.
uniform sampler2D streaks:repeat_enable,filter_linear_mipmap;
uniform bool spray=false;
uniform float layer=0.;
uniform float dense=0.;
varying vec2 seed;
void vertex(){
 if(spray){
  // Face the camera, keeping the particle's scale.
  mat4 m=MODEL_MATRIX;
  float sc=length(m[0].xyz);
  MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0]*sc*(1.-dense*.35),vec4(0.,1.,0.,0.)*sc*(1.+dense*1.8),INV_VIEW_MATRIX[2]*sc,m[3]);
  MODELVIEW_NORMAL_MATRIX=mat3(MODELVIEW_MATRIX);
  seed=m[3].xz*.013+m[3].y*.007;
 }
}
void fragment(){
 if(spray){
  float puff=texture(streaks,UV*vec2(.7,.7-dense*.5)+seed+TIME*vec2(.01,.03)).r;
  float streak=mix(1.,.55+.45*texture(streaks,vec2(UV.x*6.+seed.x*9.,UV.y*.4+seed.y)).r,dense);
  float body=pow(smoothstep(.5,0.,length(UV-.5)),1.6)*(.45+.55*puff);
  ALBEDO=vec3(.95,.97,1.);
  ROUGHNESS=1.;
  SPECULAR=0.;
  ALPHA=body*streak*COLOR.a*mix(.42,.9,dense);
 }else{
  // Translucent body behind the falling clumps: broad soft white masses, no strands.
  float drop=UV2.x;
  float x=abs(UV.x-.5)*2.;
  float m1=texture(streaks,vec2(UV.x*1.4+layer*.3,UV.y*.35-TIME*.9)).r;
  float m2=texture(streaks,vec2(UV.x*3.1+.4,UV.y*.8-TIME*1.7)).r;
  float m=smoothstep(.3,.75,m1*.65+m2*.45);
  float edge=smoothstep(1.,.6,x+(m2-.5)*.4);
  ALBEDO=mix(vec3(.72,.8,.82),vec3(.97,.98,1.),clamp(m+drop,0.,1.));
  ROUGHNESS=.8;
  SPECULAR=.3;
  ALPHA=edge*(.25+.55*m)*smoothstep(0.,.015,drop);
 }
}
