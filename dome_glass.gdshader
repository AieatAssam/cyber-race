shader_type spatial;
render_mode blend_mix,cull_disabled,depth_draw_never,specular_schlick_ggx;
// Colony dome: near-clear glass in a geodesic rib lattice, with lit entrance portals cut out.
uniform vec3 portal_a=vec3(0.);
uniform vec3 portal_b=vec3(0.);
uniform float portal_r=19.;
uniform vec3 rib:source_color=vec3(.82,.86,.9);
// farm=1: the glass is a sunlit diffuser seen from inside, warm at the rim, pale blue overhead.
uniform float farm=0.;
uniform vec3 sun_dir=vec3(0.,.3,-1.);
varying vec3 wp;
varying vec3 lpos;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;lpos=VERTEX;}
uniform sampler2D screen:hint_screen_texture,filter_linear,repeat_disable;
uniform float optics=1.;
void fragment(){
 if(distance(wp,portal_a)<portal_r || distance(wp,portal_b)<portal_r) discard;
 vec3 n=normalize(lpos);
 float lon=atan(n.x,n.z)*8.;
 float lat=asin(clamp(n.y,-1.,1.))*14.;
 vec2 g=abs(fract(vec2(lon+lat*.5,lon-lat*.5))-.5);
 float line=1.-smoothstep(.0,.018,min(g.x,g.y));
 float ring=1.-smoothstep(0.,.05,abs(fract(lat*.5)-.5));
 float r=max(line,ring*.7);
 float fres=pow(1.-abs(dot(NORMAL,VIEW)),3.);
 ALBEDO=mix(vec3(.6,.75,.85),rib,r);
 ALPHA=clamp(.03+fres*.2+r*.6,0.,1.);
 if(farm>.5){
  float up=clamp(n.y,0.,1.);
  vec3 day=mix(vec3(1.,.8,.5),vec3(.2,.48,1.),smoothstep(.0,.25,up));
  // Soft panel quilting so the diffuser is not a flat colour.
  vec2 q=abs(fract(vec2(lon,lat))-.5);
  day*=.9+.1*smoothstep(.5,.2,max(q.x,q.y));
  float inside=FRONT_FACING?0.:1.;
  // The real sun seen through the diffuser: a hot disc and a wide warm glow.
  vec3 vd=normalize(wp-CAMERA_POSITION_WORLD);
  float sd=max(dot(vd,normalize(sun_dir)),0.);
  vec3 sun=vec3(1.,.93,.78)*(pow(sd,900.)*40.+pow(sd,24.)*1.4);
  ALBEDO=mix(day,rib,r*.7);
  ALPHA=mix(clamp(.18+fres*.3+r*.5,0.,1.),.96,inside);
  EMISSION=day*mix(.25,.75,inside)*(1.-r*.5)+sun*inside*(1.-r);
  METALLIC=0.;
  ROUGHNESS=.6;
 } else {
 // Colony: nearly clear glass with thin bright ribs, so you look through it to the stars,
 // and a warm sky-glow where the lit city reflects off the lower shell.
 float thin=1.-smoothstep(.0,.007,min(g.x,g.y));
 float low=smoothstep(.6,0.,n.y);
 vec3 vd=normalize(wp-CAMERA_POSITION_WORLD);
 // City lights mirrored in the glass near the base: broken warm streaks that shift with view.
 float streak=smoothstep(.55,1.,sin(lon*9.+vd.x*6.)*sin(lat*3.1+vd.z*5.))*low;
 ALBEDO=mix(vec3(.05),rib,thin);
 METALLIC=0.;
 ROUGHNESS=.05;
 SPECULAR=.9;
 EMISSION=vec3(.75,.92,1.)*thin*(1.2+2.*low)
  +vec3(1.,.66,.38)*(low*low*.55+streak*.5)*(1.-thin)
  +vec3(.5,.65,.85)*fres*.25;
 ALPHA=clamp(.015+thin*.85+low*low*.22+streak*.15+fres*.12,0.,1.);
 if(optics>0.){
  vec3 face=faceforward(normalize(NORMAL),-VIEW,normalize(NORMAL));
  vec2 bend=(refract(-VIEW,face,.68).xy+VIEW.xy)*.011;
  vec3 through=texture(screen,SCREEN_UV+bend).rgb*vec3(.935,.97,1.);
  float layer=.24*(1.-ALPHA);
  EMISSION=(EMISSION*ALPHA+through*layer)/(ALPHA+layer);
  ALPHA+=layer;
 }
 }
}
