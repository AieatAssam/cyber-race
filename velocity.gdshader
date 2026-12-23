shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float grain;
uniform float sharpening;
uniform bool finish_edges;
uniform float flares;
uniform float amount=0.0;
uniform float rain;
uniform float cab;
uniform float boost;
uniform float heat;
uniform float draft;
uniform float adhesion = 0.0;
uniform float airbrake = 0.0;
#include "res://coverage.gdshaderinc"
void fragment(){
 vec2 v=SCREEN_UV-vec2(.5,.46);
 float mask=smoothstep(.255,.625,length(v*vec2(1.25,.88)));
 // Ease into peripheral blur without a sharp boundary around the car.
 float blur=smoothstep(.018,.20,amount*mask);
 vec2 step_uv=v*amount*mask*.009;
 vec2 uv=SCREEN_UV;
 vec2 plume=(abs(v)-vec2(.055,.254))*vec2(31.,14.);
 // Jet heat: broad swirls streaming back past the lens. One fast sine cut straight lines into a ripple.
 float swirl=sin(uv.y*92.-TIME*29.+2.1*sin(uv.x*43.+TIME*7.))+.55*sin(uv.y*167.-TIME*43.+uv.x*71.);
 uv.x+=heat*.00038*exp(-dot(plume,plume))*swirl;
 float bead=0.;
 if(cab*rain>0.) {
  for(int i=0;i<2;i++){
   vec2 cells=uv*vec2(51.,29.)*(1.+float(i)*.75);
   vec2 id=floor(cells);
   vec3 h=fract(id.xyx*vec3(.1031,.11369,.13787));
   h+=dot(h,h.yzx+19.19);
   vec2 jitter=fract((h.xx+h.yz)*h.zy);
   float age=fract(.78*TIME+jitter.x*17.);
   vec2 q=(fract(cells)-.2-.6*jitter)+vec2(0.,.19*(age-.5));
   float r=length(q);
   float drop=(1.-smoothstep(.105,.156,r))*smoothstep(.61,.74,jitter.y)*sin(age*3.14159)*rain;
   uv-=q*.043*drop;
   bead+=drop*(.07-.95*q.y);
  }
 }
 vec3 col=textureLod(screen_texture,uv,0.).rgb;
 if(blur>0.){
  vec3 original=col;
  for(int i=1;i<=3;i++){
  col+=textureLod(screen_texture,uv-step_uv*float(i),0.).rgb;
  }
  col=mix(original,col*.25,blur);
 }
 col+=bead*vec3(.64,.84,1.);
 if(finish_edges || sharpening>0.){
  vec2 dx=vec2(SCREEN_PIXEL_SIZE.x,0.),dy=vec2(0.,SCREEN_PIXEL_SIZE.y);
  vec3 a=texture(screen_texture,uv-dx).rgb,b=texture(screen_texture,uv+dx).rgb;
  vec3 c=texture(screen_texture,uv-dy).rgb,d=texture(screen_texture,uv+dy).rgb;
  vec3 mean=(a+b+c+d)*.25;
  if(finish_edges && blur<.99){
   // Follow the local edge tangent. The small cross-edge contribution
   // softens single-pixel steps without sharpening the bloom halo.
   vec3 luma=vec3(.25,.62,.13);
   vec2 g=vec2(dot(b-a,luma),dot(d-c,luma));
   float contrast=length(g);
   vec2 offset=vec2(-g.y,g.x)*SCREEN_PIXEL_SIZE*(1.12/max(contrast,.001));
   vec3 along=.5*(textureLod(screen_texture,uv-offset,0.).rgb+textureLod(screen_texture,uv+offset,0.).rgb);
   // Keep flat gradients intact. Suppress isolated reflection noise and
   // checkerboard residuals before following coherent edges.
   float residual=length(mean-col);
   col=mix(col,mean,.46*smoothstep(.013,.074,residual)*(1.-smoothstep(.04,.19,contrast)));
   col=mix(col,mix(along,mean,.12),.62*smoothstep(.025,.19,contrast));
  }
  vec3 delta=(col-mean)*(1.-blur);
  col=clamp(col+delta*sharpening,min(col,min(min(a,b),min(c,d))),max(col,max(max(a,b),max(c,d))));
 }
 if(boost*mask>.001){
  // Shift red and blue as differences: sampling them afresh would undo their share of the blur above.
  vec3 at=textureLod(screen_texture,uv,0.).rgb;
  col.r+=(textureLod(screen_texture,uv+v*.0008,0.).r-at.r)*boost*mask;
  col.b+=(textureLod(screen_texture,uv-v*.0008,0.).b-at.b)*boost*mask;
  col=max(col,vec3(0.));
 }
 vec2 p=vec2(atan(v.y,v.x),length(v)-TIME*.71)*vec2(93.,12.);
 float streak=edge_aa(.972,fract(sin(dot(floor(p),vec2(41.,13.)))*4432.))*smoothstep(.38,.5,fract(p.x))*(1.-smoothstep(.5,.62,fract(p.x)))*sin(fract(p.y)*3.14);
 streak*=1.-smoothstep(.16,.48,length(fwidth(p)));
 col+=vec3(.37,.64,.92)*streak*mask*(.004*rain+.045*boost+.14*draft+.16*airbrake+.10*adhesion);
 if(adhesion>.01){
  col+=vec3(.12,.52,1.)*adhesion*smoothstep(.36,.68,length(v))*(.10+.05*sin(TIME*14.));
 }
 col+=grain*.028*(fract(sin(dot(FRAGCOORD.xy+TIME,vec2(12.9898,78.233)))*43758.54)-.5);
 if(flares>.0){
  vec3 hot=max(texture(screen_texture,vec2(.5)-v*.72).rgb-vec3(.79),vec3(0.));
  col+=hot.bgr*.23+max(col-.82,vec3(0.))*.16;
 }
 COLOR=vec4(col*(1.-mask*.08*boost),1.);
}
