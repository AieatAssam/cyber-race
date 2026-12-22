shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
// Spray the gale tears off the breaking crests: soft streaked cards that ride the swell of ocean_sea downwind, so the tops
// smoke instead of ending in a clean edge. VERTEX.xy -1..1 across the card, UV2 its place in a square that wraps round the camera.
#include "res://ocean_waves.gdshaderinc"
uniform sampler2D foam_tex:repeat_enable,filter_linear_mipmap;
uniform float flash=0.;
const float RANGE=520.;
varying float strength;
varying vec2 metres;
void vertex(){
 vec2 cam=INV_VIEW_MATRIX[3].xz; float t=TIME;
 vec2 p=UV2*RANGE+WIND*t*15.; p=cam+mod(p-cam+RANGE*.5,RANGE)-RANGE*.5;
 vec2 slope=vec2(0.); float h=0.; swells(p,t,slope,h);
 vec2 off=p-cam; float dist=length(off);
 vec2 q=vec2(dot(p,WIND),dot(p,vec2(-WIND.y,WIND.x)));
 float group=smoothstep(.4,.75,textureLod(foam_tex,(q-vec2(t*6.8,0.))/vec2(610.,430.),2.).b);
 strength=smoothstep(3.,7.5,h)*(.3+.7*group)*smoothstep(14.,40.,dist)*(1.-smoothstep(.36*RANGE,.5*RANGE,dist));
 // Leaning with the wind, seen from wherever the camera is.
 vec2 side=normalize(vec2(-off.y,off.x)+1e-4); float blow=dot(side,WIND);
 float r=fract(UV2.x*17.3); vec2 size=vec2(mix(9.,15.,abs(blow)),mix(2.4,4.6,r));
 metres=VERTEX.xy*size+UV2*300.-vec2(sign(blow)*t*7.,0.);
 vec3 at=vec3(p.x,MODEL_MATRIX[3].y+cap(h)+size.y*.45,p.y);
 at+=vec3(side.x,0.,side.y)*VERTEX.x*size.x+vec3(0.,1.,0.)*(VERTEX.y*size.y+VERTEX.x*sign(blow)*size.y*.35);
 UV=VERTEX.xy;
 if(strength<.02) at=vec3(0.,-1e4,0.);
 POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(at,1.);
}
void fragment(){
 float streak=texture(foam_tex,metres/vec2(34.,7.)).r*.65+texture(foam_tex,metres/vec2(15.,4.)+.4).r*.5;
 float body=max(1.-dot(UV,UV),0.);
 ALPHA=clamp(body*smoothstep(.25,1.05,streak*.8+body*.45)*strength*.55,0.,1.);
 ALBEDO=mix(HORIZON,vec3(.42,.47,.49),.55)*(1.+1.5*flash);
}
