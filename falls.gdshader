shader_type spatial;
render_mode cull_disabled,depth_draw_never;
// Falling water. Sheet: UV.x across in metres, UV2.x is 0 at the lip and 1 at the foot,
// UV2.y the drop in metres. The pattern rides on fall time, so it stretches and speeds up as the
// water does; the sheet frays into strands and comets on the way down.
// Spray: soft billboards that rise, drift and fade; COLOR.a carries their life.
uniform sampler2D streaks:repeat_enable,filter_linear_mipmap;
uniform sampler2D water:repeat_enable,filter_linear_mipmap_anisotropic;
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
  // tools/fall_water.py: R threads, G clumps with torn veils above them, B mist. Three sizes ride down together.
  vec3 a=texture(water,vec2((x+bend*.2*t)/11.,(t-TIME)*.42)).rgb;
  vec3 b=texture(water,vec2((x+bend*.3*t)/23.+.37,(t-TIME)*.27)).rgb;
  vec2 c=texture(water,vec2((x+bend*.15*t)/6.1+.2,(t-TIME)*.58)).rg;
  // Where the water is thick holds its place on the lip and wanders as it falls.
  float hold=texture(water,vec2((x+bend*.2*t)/37.+.6,t*.05-TIME*.012)).b;
  float fray=smoothstep(0.,.5,drop);
  float thread=a.r*.5+c.r*.3+b.r*.2, clump=a.g*.9+b.g*.8+c.g*.4;
  float thick=hold*.7+b.b*.45+.3*(1.-fray)-.25;
  // Rock stands through a mountain fall: water parts round it, then bursts white off the ledge below.
  float y=drop*UV2.y;
  float crag=texture(streaks,vec2(x*.026+.7,y*.0085)).r, ledge=fract(y*.043+hold*.5+x*.012);
  thick=mix(thick,thick*mix(.35,1.,smoothstep(.76,.56,crag))+.3*smoothstep(.25,0.,ledge),wild*smoothstep(.03,.12,drop));
  // The rim comes apart into threads and drifting veil, never a cut edge.
  float rim=1.-abs(side)+(hold-.5)*.6*fray+(thread-.5)*.5+(b.b-.5)*.35*fray-.12;
  float edge=smoothstep(0.,mix(.35,.8,fray),rim);
  // Thickness decides what shows through; the threads and clumps carry the light and shade, so white never clips flat.
  float body=clamp(thick*(.45+.75*thread)+clump*.75,0.,1.6);
  ALBEDO=mix(vec3(.30,.38,.43),vec3(.86,.90,.93),pow(clamp(.30+.35*thread+.75*clump+.25*(thick-.4),0.,1.),1.3));
  BACKLIGHT=vec3(.24,.28,.30)*clamp(body,0.,1.)*wild; // spray passes light on, so a fall in shade still reads white
  ROUGHNESS=.8;
  SPECULAR=.3;
  ALPHA=edge*min(.96,1.-exp(-2.2*pow(body,1.5)))*smoothstep(0.,.012,drop);
 }
}
