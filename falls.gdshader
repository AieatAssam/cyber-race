shader_type spatial;
render_mode cull_disabled,depth_draw_never;
// Falling water. Sheet: UV.y runs down the fall in widths, UV2.x is 0 at the lip
// and 1 at the foot. Three layers of streaks fall at different speeds, the sheet
// tears into strands as it drops and turns to white water at the foot.
// Spray: soft billboards that rise, drift and fade; COLOR.a carries their life.
uniform sampler2D streaks:repeat_enable,filter_linear_mipmap;
uniform bool spray=false;
uniform float layer=0.;
varying vec2 seed;
void vertex(){
 if(spray){
  // Face the camera, keeping the particle's scale.
  mat4 m=MODEL_MATRIX;
  float sc=length(m[0].xyz);
  MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0]*sc,INV_VIEW_MATRIX[1]*sc,INV_VIEW_MATRIX[2]*sc,m[3]);
  MODELVIEW_NORMAL_MATRIX=mat3(MODELVIEW_MATRIX);
  seed=m[3].xz*.013+m[3].y*.007;
 }
}
void fragment(){
 if(spray){
  float puff=texture(streaks,UV*.7+seed+TIME*vec2(.01,.03)).r;
  float body=pow(smoothstep(.5,0.,length(UV-.5)),1.6)*(.45+.55*puff);
  ALBEDO=vec3(.95,.97,1.);
  ROUGHNESS=1.;
  SPECULAR=0.;
  ALPHA=body*COLOR.a*.42;
 }else{
  float x=abs(UV.x-.5)*2.;
  float drop=UV2.x;
  float t=TIME*(1.+layer*.35);
  float fray=texture(streaks,vec2(UV.x*2.+layer*.37,UV.y*.25-t*.2)).r-.5;
  float edge=smoothstep(1.,.35,x+fray*(.7+.8*drop));
  // Broad curtains stay readable from across the gorge; fine streaks ride on them.
  float a=texture(streaks,vec2(UV.x*2.2+layer*.53,UV.y*.06-t*.3)).r;
  float b=texture(streaks,vec2(UV.x*11.+.3+layer*.71,UV.y*.2-t*.75)).r;
  float c=texture(streaks,vec2(UV.x*1.1+.7,UV.y*.4-t*.5)).r;
  float d=texture(streaks,vec2(UV.x*27.+layer*.19,UV.y*.12-t*1.1)).r;
  float f=smoothstep(.42,.64,(a*.6+b*.4+c*.25+d*.2)/1.45);
  // The sheet holds together at the lip, then tears into strands with gaps.
  float gaps=smoothstep(.36+.14*drop+.08*layer,.6+.1*drop,(a*.5+b*.3+d*.35)/1.15+.08);
  float foot=smoothstep(.8,1.,drop);
  float lip=smoothstep(0.,.04,drop);
  // Aerated: mostly white water over a cool green-grey body, whitest on the front strands.
 ALBEDO=mix(mix(vec3(.22,.38,.44),vec3(.62,.74,.78),lip),vec3(.96,.98,1.),max(min(f*lip+.25*layer,1.),foot));
  ROUGHNESS=mix(.12,.9,max(f,foot));
  SPECULAR=.5;
  ALPHA=edge*mix(.9,gaps,lip)*mix(.55+.45*f,1.,foot)*smoothstep(0.,.015,drop)*mix(1.,.8,min(layer,1.))*(layer>1.5?.75*gaps:1.);
 }
}
