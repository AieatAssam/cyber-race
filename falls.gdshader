shader_type spatial;
render_mode cull_disabled,depth_draw_never;
// Falling water. Sheet: UV.x across in metres, UV2.x is 0 at the lip and 1 at the foot,
// UV2.y the drop in metres. The pattern rides on fall time, so it stretches and speeds up as the
// water does; the sheet frays into strands and comets on the way down.
// Spray: soft billboards that rise, drift and fade; COLOR.a carries their life.
uniform sampler2D streaks:repeat_enable,filter_linear_mipmap;
uniform bool spray=false;
uniform float dense=0.;
uniform float wild=0.; // a mountain stream: ragged edges, white even in shade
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
  float drop=UV2.x;
  float t=sqrt(drop*UV2.y/4.9);
  float x=UV.x, side=UV.y;
  float bend=(texture(streaks,vec2(x*.011,t*.09-TIME*.09)).r-.5)*5.;
  // Strands hold their place on the lip and wander as they fall; comets ride down them.
  float strand=texture(streaks,vec2((x+bend*t*.3)*.034,t*.05-TIME*.012)).r;
  float fall=texture(streaks,vec2((x+bend*.5)*.047+.3,(t-TIME)*.17)).r;
  float comet=texture(streaks,vec2((x+bend*.3)*.10,(t-TIME)*.34+strand)).r;
  float fine=texture(streaks,vec2(x*.27+bend*.03,(t-TIME)*.71)).r;
  float m=strand*.5+fall*.55+comet*.35+fine*.18-.79;
  float fray=smoothstep(0.,.5,drop);
  float body=smoothstep(-.3-.1*(1.-fray),.32,m);
   // Rock stands through a mountain fall: water parts round it, then bursts white off the ledge below.
  float y=drop*UV2.y;
  float crag=texture(streaks,vec2(x*.026+.7,y*.0085)).r;
  float ledge=fract(y*.043+strand*1.3+x*.012);
  body=mix(body,body*smoothstep(.74,.56,crag)*mix(1.,.45,smoothstep(.55,.95,ledge))+.35*smoothstep(.25,.0,ledge)*comet,wild*smoothstep(.03,.12,drop));
  body=clamp(body,0.,1.);
  float edge=smoothstep(1.,.5,abs(side)+(strand-.5)*mix(.9,.5+.9*fray,wild)+(comet-.5)*mix(.35,.5,wild)*fray);
  // Thin water is grey-green and see-through, broken water white, lit from above by its own folds.
  ALBEDO=mix(vec3(.50,.60,.62),vec3(.93,.96,.98),smoothstep(.1,.85,body*(.7+.6*(comet*.6+fine*.4))));
  BACKLIGHT=vec3(.30,.34,.36)*body*wild; // spray passes light on, so a fall in shade still reads white
  ROUGHNESS=.8;
  SPECULAR=.3;
  ALPHA=edge*mix(.16,.93,body)*smoothstep(0.,.012,drop);
 }
}
