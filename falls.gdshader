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
  // Clumped strands: the sheet is split into columns, each a soft-edged rope of water with its own
  // thickness, speed and phase. Strands spread and merge toward the foot, aerating to white.
  float drop=UV2.x;
  float n=11.+layer*5.;
  float wob=texture(streaks,vec2(UV.x*1.3+layer*.3,UV.y*.05)).r-.5;
  float u=UV.x*n+wob*1.6*drop;
  float id=floor(u);
  float h=fract(sin(id*12.9898+layer*78.233)*43758.5453);
  float h2=fract(h*91.7);
  float speed=.55+h*.7+layer*.15;
  float thick=mix(.22,.48,h2)+drop*.3;
  float cx=abs(fract(u)-.5-(h-.5)*.25)*2.;
  float rope=smoothstep(thick+.3,thick*.2,cx);
  float t=TIME*speed;
  // Lengthwise texture: pulses of denser water racing down each strand.
  float lump=texture(streaks,vec2(id*.137+UV.x*.8,UV.y*.7-t*1.2+h)).r;
  float fine=texture(streaks,vec2(UV.x*9.+h,UV.y*1.6-t*2.4)).r;
  float body=rope*smoothstep(.28,.6,lump*.7+fine*.45);
  // Near the lip the sheet is whole; the foot is a mass of white water.
  float lip=1.-smoothstep(0.,.12,drop);
  float foot=smoothstep(.7,1.,drop);
  float x=abs(UV.x-.5)*2.;
  float edge=smoothstep(1.,.75,x+(fine-.5)*.3);
  float a=max(body,max(lip*.85,foot*smoothstep(.2,.7,lump+fine*.4)));
  float aer=clamp(drop*1.2+fine*.3+layer*.15,0.,1.);
  ALBEDO=mix(vec3(.3,.45,.5),vec3(.97,.98,1.),max(aer,foot));
  ROUGHNESS=mix(.1,.85,aer);
  SPECULAR=.5;
  ALPHA=a*edge*smoothstep(0.,.015,drop)*mix(.95,.8,min(layer,1.));
 }
}
