shader_type spatial;
render_mode blend_mix,unshaded,cull_disabled,depth_draw_never,shadows_disabled;
// The last skin of ice before the foundry: furnace light pouring through it, fractures
// racing out from the centre as the car closes (crack 0..1), gone once it is broken.
uniform float crack=0.;
uniform float radius=30.;
varying vec2 lp;
void vertex(){lp=VERTEX.xy;}
vec2 h22(vec2 p){return fract(sin(vec2(dot(p,vec2(127.1,311.7)),dot(p,vec2(269.5,183.3))))*43758.5453);}
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
float edges(vec2 p){
 vec2 i=floor(p),f=fract(p); float d1=8.,d2=8.;
 for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){vec2 g=vec2(float(x),float(y)); float d=length(g+h22(i+g)-f); if(d<d1){d2=d1;d1=d;}else if(d<d2){d2=d;}}
 return d2-d1;
}
void fragment(){
 vec2 c=lp-vec2(0.,-3.);
 float r=length(c)/radius;
 float thick=vn(lp*.12)*.6+vn(lp*.4)*.4;
 float reach=crack*1.5;
 float fr=smoothstep(.07,.0,edges(lp*.16))*smoothstep(reach,reach-.35,r)+.6*smoothstep(.05,.0,edges(lp*.5+3.))*smoothstep(reach*.7,reach*.7-.3,r);
 float through=(1.-thick)*.8+.3;
 float pulse=.85+.15*sin(TIME*5.+r*9.);
 vec3 col=vec3(1.,.3,.03)*through*(1.2+crack*2.)*pulse+vec3(1.,.8,.4)*fr*(4.+8.*crack);
 col+=vec3(1.,.55,.15)*exp(-r*3.)*crack*4.;
 ALBEDO=col*.53;
 ALPHA=smoothstep(1.02,.94,r)*(1.-smoothstep(.72,1.,crack));
}
