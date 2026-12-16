shader_type spatial;
render_mode blend_mix,cull_disabled,depth_draw_never,specular_schlick_ggx;
// Colony dome: near-clear glass in a geodesic rib lattice, with lit entrance portals cut out.
uniform vec3 portal_a=vec3(0.);
uniform vec3 portal_b=vec3(0.);
uniform float portal_r=19.;
uniform vec3 rib:source_color=vec3(.82,.86,.9);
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
 METALLIC=r*.6;
 ROUGHNESS=mix(.05,.35,r);
 EMISSION=vec3(.4,.8,1.)*r*smoothstep(.06,0.,n.y)*2.;
}
