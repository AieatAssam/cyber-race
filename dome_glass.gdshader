shader_type spatial;
render_mode blend_mix,cull_disabled,depth_draw_never,specular_schlick_ggx;
// Dome glazing between the real ribs of moon_farm.glb DomeRib and DomeNet: near clear, so stars and Earth
// show through, with the lit interior mirrored low on the shell. The road portals are cut out.
uniform vec3 portal_a=vec3(0.);
uniform vec3 portal_b=vec3(0.);
uniform float portal_r=19.;
uniform vec3 glow:source_color=vec3(1.,.66,.38);
varying vec3 wp;
varying vec3 lpos;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;lpos=VERTEX;}
uniform sampler2D screen:hint_screen_texture,filter_linear,repeat_disable;
uniform float optics=1.;
void fragment(){
 if(distance(wp,portal_a)<portal_r || distance(wp,portal_b)<portal_r) discard;
 float low=smoothstep(.45,0.,normalize(lpos).y);
 float fres=pow(1.-abs(dot(NORMAL,VIEW)),3.);
 ALBEDO=vec3(.04,.05,.06);
 METALLIC=0.;
 ROUGHNESS=.05;
 SPECULAR=.9;
 EMISSION=glow*low*low*.1+vec3(.4,.55,.8)*fres*.12;
 ALPHA=clamp(.02+low*low*.12+fres*.14,0.,1.);
 if(optics>0.){
  vec3 face=faceforward(normalize(NORMAL),-VIEW,normalize(NORMAL));
  vec2 bend=(refract(-VIEW,face,.68).xy+VIEW.xy)*.011;
  vec3 through=texture(screen,SCREEN_UV+bend).rgb*vec3(.935,.97,1.);
  float layer=.24*(1.-ALPHA);
  EMISSION=(EMISSION*ALPHA+through*layer)/(ALPHA+layer);
  ALPHA+=layer;
 }
}
