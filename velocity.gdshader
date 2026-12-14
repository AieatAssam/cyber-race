shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float grain;
uniform float sharpening;
uniform bool finish_edges;
uniform float flares;
uniform float amount=0.0;
uniform float rain;
uniform float boost;
uniform float heat;
uniform float draft;
#include "res://coverage.gdshaderinc"
void fragment(){
 vec2 v=SCREEN_UV-vec2(.5,.46);
 float mask=smoothstep(.255,.625,length(v*vec2(1.25,.88)));
 vec2 step_uv=v*amount*mask*.006;
 vec2 uv=SCREEN_UV;
 vec2 plume=(abs(v)-vec2(.055,.254))*vec2(31.,14.);
 uv.x+=heat*.0025*exp(-dot(plume,plume))*sin(TIME*70.+uv.y*315.);
 vec3 col=textureLod(screen_texture,uv,0.).rgb;
 for(int i=1;i<=5;i++){
  col+=textureLod(screen_texture,uv-step_uv*float(i),0.).rgb;
 }
 col/=6.;
 if(finish_edges || sharpening>0.){
  vec2 dx=vec2(SCREEN_PIXEL_SIZE.x,0.),dy=vec2(0.,SCREEN_PIXEL_SIZE.y);
  vec3 a=texture(screen_texture,uv-dx).rgb,b=texture(screen_texture,uv+dx).rgb;
  vec3 c=texture(screen_texture,uv-dy).rgb,d=texture(screen_texture,uv+dy).rgb;
  vec3 mean=(a+b+c+d)*.25;
  if(finish_edges){
   // Follow the local edge tangent. The small cross-edge contribution
   // softens single-pixel steps without sharpening the bloom halo.
   vec3 luma=vec3(.25,.62,.13);
   vec2 g=vec2(dot(b-a,luma),dot(d-c,luma));
   float contrast=length(g);
   vec2 offset=vec2(-g.y,g.x)*SCREEN_PIXEL_SIZE*(1.12/max(contrast,.001));
   vec3 along=.5*(textureLod(screen_texture,uv-offset,0.).rgb+textureLod(screen_texture,uv+offset,0.).rgb);
   col=mix(col,mix(along,mean,.49),.68*smoothstep(.045,.23,contrast));
  }
  vec3 delta=col-mean;
  col=clamp(col+delta*sharpening,min(col,min(min(a,b),min(c,d))),max(col,max(max(a,b),max(c,d))));
 }
 col.r=mix(col.r,texture(screen_texture,uv+v*.0025).r,boost*mask);
 col.b=mix(col.b,texture(screen_texture,uv-v*.0025).b,boost*mask);
 vec2 p=vec2(atan(v.y,v.x),length(v)-TIME*.71)*vec2(93.,12.);
 float streak=edge_aa(.972,fract(sin(dot(floor(p),vec2(41.,13.)))*4432.))*smoothstep(.38,.5,fract(p.x))*(1.-smoothstep(.5,.62,fract(p.x)))*sin(fract(p.y)*3.14);
 col+=vec3(.37,.64,.92)*streak*mask*(.035*rain+.48*boost+.08*draft);
 col+=grain*.028*(fract(sin(dot(FRAGCOORD.xy+TIME,vec2(12.9898,78.233)))*43758.54)-.5);
 if(flares>.0){
  vec3 hot=max(texture(screen_texture,vec2(.5)-v*.72).rgb-vec3(.79),vec3(0.));
  col+=hot.bgr*.23+max(col-.82,vec3(0.))*.16;
 }
 COLOR=vec4(col*(1.-mask*.24*boost),1.);
}
