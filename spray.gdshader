shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
// A storm wave exploding against the sea wall. Each card plays a burst that was simulated drop by drop and
// lit from the sky (tools/ocean_spray.py). Two dozen of them, all different, stand along the wall and go off in turn as the
// wave runs down it, so there is depth to drive into and no two jets match.
// Local metres: +x sea (wall at 14), y above the deck, +z back along the road. VERTEX.xy 0..1 across the card, .z its place.
uniform sampler2D cells:repeat_disable,filter_linear_mipmap;
uniform sampler2D foam_tex:repeat_enable,filter_linear_mipmap;
uniform sampler2D depth_tex:hint_depth_texture,filter_nearest;
uniform float flash=0.;
uniform vec3 light:source_color=vec3(.80,.86,.89);
uniform vec3 shade:source_color=vec3(.20,.26,.29);
uniform float thin=0.; // 1 on the low tiers: every other card
instance uniform float age=-1.;  // seconds since the burst began at the near end
instance uniform float seed=0.;
instance uniform float power=1.; // height of the jets, 1 for the big strike
const float LIFE=2.9,FRAMES=32.;
varying flat vec4 at; // first frame, blend, sheet offset, cover
varying vec2 cell;
varying vec2 metres;
float h11(float p){p=fract(p*.1031);p*=p+33.33;return fract(p*(p+p));}
void vertex(){
 float id=UV2.x; float r=h11(id*7.3+seed*91.),r2=h11(id*3.1+seed*57.+4.);
 // Runs of tall jets and of low ones, never a level top.
 float tall=.5+.5*sin(VERTEX.z*.16+seed*40.)*sin(VERTEX.z*.071+seed*17.);
 float size=mix(.42,1.12,clamp(.65*tall+.5*r,0.,1.))*mix(.62,1.,power)*smoothstep(46.,30.,abs(VERTEX.z));
 float tau=(age-(42.-VERTEX.z)/120.-r2*.4)/sqrt(size+.001); // a lower jet is over sooner
 if(tau<=0.||tau>=LIFE||size<.1||(thin>.5&&mod(id,2.)>.5)){VERTEX=vec3(0.);}
 else{
  float f=tau/LIFE*(FRAMES-1.);
  at=vec4(floor(f),fract(f),floor(r*2.)*FRAMES,mix(1.,1.5,thin));
  // Only the part of the cell the water has reached.
  float left=mix(24.-min(24.,5.+15.*tau),32.,VERTEX.x),up=min(32.,7.+26.*tau)*VERTEX.y;
  cell=vec2(left,32.-up)/32.; metres=vec2(left,up)+id*13.7;
  vec3 foot=vec3(14.+2.6*r2,-.3,VERTEX.z+(r-.5)*5.);
  // Turned part of the way to the camera, so it is never seen edge on.
  vec3 eye=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz-foot;
  float turn=clamp(atan(eye.x,max(abs(eye.z),2.)),-1.1,1.1)*.6;
  // The big strike goes right over the road; the small ones fall on its edge.
  float x=(left-24.)*size*mix(.85,1.2,r2)*mix(1.,1.35,smoothstep(.6,1.,power)*step(left,24.));
  VERTEX=foot+vec3(x*cos(turn),(up-2.)*size,-x*sin(turn));
 }
}
vec2 sheet(vec2 c,float f){f+=at.z;return (clamp(c,vec2(.004),vec2(.996))+vec2(mod(f,8.),floor(f/8.)))/8.;}
void fragment(){
 // Each frame is carried along its own motion to meet the next, so nothing ghosts.
 vec2 go=(texture(cells,sheet(cell,at.x)).rb-.5)/5.;
 vec4 a=texture(cells,sheet(cell-go*at.y,at.x)),b=texture(cells,sheet(cell+go*(1.-at.y),min(at.x+1.,FRAMES-1.)));
 vec2 v=mix(a.ga,b.ga,at.y); float cover=v.y,lit=v.x;
 // Close up, the thin parts break into drops drawn out along their fall.
 float dist=length(VERTEX);
 // Two samples at odd angles, because one alone shows its net of bubbles.
 vec2 fall=vec2(at.x+at.y)*vec2(.004,.012);
 float drop=texture(foam_tex,mat2(vec2(.8,.6),vec2(-.6,.8))*metres/vec2(9.,13.)+fall).g*texture(foam_tex,mat2(vec2(.5,-.87),vec2(.87,.5))*metres/vec2(5.3,7.9)-fall).g;
 float near=smoothstep(9.,22.,dist)*(1.-smoothstep(25.,90.,dist));
 cover*=1.+near*(1.-cover)*(smoothstep(.12,.5,drop)*1.2-.6);
 float z=texture(depth_tex,SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
 z=z*2.-1.;
#endif
 vec4 sp=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,z,1.);
 cover*=clamp((VERTEX.z-sp.z/sp.w)/2.5,0.,1.);
 // Thinner right in front of the lens, so the player's own car stays readable.
 cover*=smoothstep(1.,7.,dist)*mix(.4,1.,smoothstep(7.,26.,dist));
 ALPHA=clamp(cover*at.w,0.,1.)*.86;
 ALBEDO=mix(shade,light,smoothstep(0.,.95,lit))*(1.+flash*.6);
}
