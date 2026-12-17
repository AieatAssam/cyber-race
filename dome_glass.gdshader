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
 METALLIC=r*.6;
 ROUGHNESS=mix(.05,.35,r);
 // Lit structural ribs, brightest at the footing; panels carry a faint cool glow so the shell reads
 // as glass against the stars without hiding them.
 vec2 pc=abs(fract(vec2(lon+lat*.5,lon-lat*.5))-.5);
 float panel=smoothstep(.5,.1,max(pc.x,pc.y));
 EMISSION=vec3(.4,.8,1.)*r*(.7+1.6*smoothstep(.12,0.,n.y))+vec3(.08,.14,.24)*panel*(1.-r)*(.6+.4*n.y);
 ALPHA=max(ALPHA,.07*(1.-r));
 // Glass over a lit city: the towers' warm light washes the lower shell, and a cool sheen
 // rides the curve at grazing angles. Thin enough that stars and Earth still show.
 float low=smoothstep(.75,0.,n.y);
 EMISSION+=vec3(1.,.62,.32)*low*.4*(1.-r)+vec3(.45,.6,.8)*fres*.6;
 ALPHA=max(ALPHA,.05+low*.08+fres*.25);
 }
}
