shader_type canvas_item;
// Camera-side water: under water the image shimmers more toward the distance (horizon band),
// loses red, and a refracting meniscus line sweeps across when the camera crosses the surface.
// Above water after a plunge or breach: drops on the lens.
uniform sampler2D screen:hint_screen_texture,filter_linear_mipmap;
uniform float wet=0.;
uniform float hit=0.;     // 1 as a wave breaks over the camera: a sheet of water runs across
uniform float under=0.;     // 1 fully submerged view
uniform float line_v=-9.;   // screen v of the waterline (0 top .. 1 bottom), off-screen when far
uniform float below_up=1.;  // 1: water is below the line on screen, -1: above
uniform vec3 grade=vec3(.8,.97,1.05);
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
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
   float sc=5.+float(l)*7.;
   vec2 p=uv*vec2(sc*asp,sc);
   float col=floor(p.x);
   float slide=step(.6,h21(vec2(col,float(l))));
   p.y-=TIME*(.3+.5*h21(vec2(col,3.)))*slide;
   vec2 c=floor(p);
   if(h21(c+float(l)*7.1)>wet*.2) continue;
   vec2 f=fract(p)-vec2(.3+.4*h21(c),.3+.4*h21(c+1.7));
   float rad=.07+.12*h21(c+2.3);
   float d=length(f*vec2(1.,.86))+.05*(vn(f*9.+c)-.5);
   float drop=smoothstep(rad,rad*.6,d);
   float trail=slide*smoothstep(.025,.0,abs(f.x))*step(0.,f.y)*smoothstep(.6,.0,f.y)*.7;
   off+=-f*drop*2.4/sc+vec2(0.,trail*.002);
   blur=max(blur,trail);
   // Out of focus this close: soft edges, the world upside down inside, a faint bright rim.
   blur=max(blur,drop*.8);
   lit+=drop*(smoothstep(rad*.4,rad*.9,d)*.05*step(0.,f.y)-smoothstep(rad*.5,rad,d)*.05);
  }
 }
 // Running water: a slanting sheet that bends the picture and blurs it, tearing as it drains.
 float sheet=0.;
 if(hit>0.){
  vec2 p=vec2(uv.x*asp*2.2+uv.y*.7+TIME*3.2,uv.y*1.5-TIME*1.4);
  float n=vn(p)*.6+vn(p*2.7+3.)*.3+vn(p*6.1)*.1;
  sheet=smoothstep(.8-.38*hit,1.-.38*hit,n)*smoothstep(0.,.3,hit);
  off+=vec2(vn(p*2.1+9.)-.5,vn(p*1.7+21.)-.5)*.07*sheet;
  blur=max(blur,sheet*1.1);
 }
 vec2 q=uv+(o+off*max(wet,sheet))*optics;
 vec3 col=textureLod(screen,q,blur*2.*wet*optics).rgb;
 if(men*optics>.01){col.r=textureLod(screen,q+vec2(.0012,0.),0.).r;col.b=textureLod(screen,q-vec2(.0012,0.),0.).b;}
 col=mix(col,col*grade,m);
 col+=men*vec3(.25,.35,.38)+lit*wet;
 col=mix(col,vec3(.36,.4,.42)*(.6+dot(col,vec3(.5))),sheet*.3);
 COLOR=vec4(col,1.);
}
