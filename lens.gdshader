shader_type canvas_item;
// Camera-side water: under water the image shimmers more toward the distance (horizon band),
// loses red, and a refracting meniscus line sweeps across when the camera crosses the surface.
// Above water after a plunge or breach: drops on the lens.
uniform sampler2D screen:hint_screen_texture,filter_linear_mipmap;
uniform float wet=0.;
uniform float under=0.;     // 1 fully submerged view
uniform float line_v=-9.;   // screen v of the waterline (0 top .. 1 bottom), off-screen when far
uniform float below_up=1.;  // 1: water is below the line on screen, -1: above
uniform vec3 grade=vec3(.8,.97,1.05);
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
uniform float optics=1.;
void fragment(){
 vec2 uv=SCREEN_UV;
 float asp=SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x;
 // Which side of the waterline this pixel is on.
 float side=(uv.y-line_v)*below_up;
 float m=line_v<-5.?under:clamp(side*80.+.5,0.,1.);
 float men=line_v<-5.?0.:exp(-abs(uv.y-line_v+.004*sin(uv.x*30.+TIME*6.))*90.);
 // Shimmer: strongest in a band round the horizon (where the far scene is), gentle elsewhere.
 float far=exp(-pow((uv.y-.45)*3.2,2.));
 vec2 o=vec2(sin(uv.y*24.+TIME*1.6)+.6*sin(uv.y*13.-TIME*1.1),cos(uv.x*19.+TIME*1.3))*(.00012+.0006*far)*m;
 o.y+=men*.03;
 vec2 off=vec2(0.); float lit=0.,blur=0.;
 if(wet>0.){
  for(int l=0;l<3;l++){
   float sc=9.+float(l)*6.;
   vec2 p=uv*vec2(sc/asp,sc);
   float col=floor(p.x);
   float slide=step(.6,h21(vec2(col,float(l))));
   p.y-=TIME*(.3+.5*h21(vec2(col,3.)))*slide;
   vec2 c=floor(p);
   if(h21(c+float(l)*7.1)>wet*.45) continue;
   vec2 f=fract(p)-vec2(.3+.4*h21(c),.3+.4*h21(c+1.7));
   float rad=.07+.12*h21(c+2.3);
   float d=length(f);
   float drop=smoothstep(rad,rad*.75,d);
   float trail=slide*smoothstep(.025,.0,abs(f.x))*step(0.,f.y)*smoothstep(.6,.0,f.y)*.7;
   off+=-f*drop*1.6/sc+vec2(0.,trail*.002);
   blur=max(blur,trail);
   lit+=drop*smoothstep(rad*.7,0.,length(f+vec2(rad*.35,rad*.4)))*.5-drop*smoothstep(rad*.6,rad,d)*.15;
  }
 }
 vec2 q=uv+(o+off*wet)*optics;
 vec3 col=textureLod(screen,q,blur*2.*wet*optics).rgb;
 if(men*optics>.01){col.r=textureLod(screen,q+vec2(.0012,0.),0.).r;col.b=textureLod(screen,q-vec2(.0012,0.),0.).b;}
 col=mix(col,col*grade,m);
 col+=men*vec3(.25,.35,.38)+lit*wet;
 COLOR=vec4(col,1.);
}
