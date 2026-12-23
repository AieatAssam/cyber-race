shader_type spatial;
render_mode unshaded, fog_disabled;
#include "res://coverage.gdshaderinc"
// Glass curtain wall. The planar camera supplies the street; each pane hangs a little out of true and shows its own piece of it.
uniform sampler2D reflection : filter_linear,repeat_disable;
uniform float live=1.;
varying vec3 at; // metres along the wall, height; view distance
varying vec3 wp;
varying vec3 wn;
void vertex(){
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
 at=vec3(dot(wp.xz,normalize(vec2(wn.z,-wn.x)+.0001)),wp.y,0.);
}
float hash(vec2 p){ vec3 q=fract(p.xyx*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
void fragment(){
 vec2 bay=vec2(2.5,3.6);
 vec2 g=at.xy/bay,id=floor(g),uv=fract(g);
 vec2 fp=fwidth(at.xy)/bay;
 float near=1.-smoothstep(.12,.5,max(fp.x,fp.y));
 vec3 ray=normalize(wp-CAMERA_POSITION_WORLD);
 float face=clamp(-dot(ray,normalize(wn)),0.,1.);
 vec2 bend=(vec2(hash(id),hash(id+31.))-.5)*vec2(.007,.009)+(uv-.5)*vec2(.004,.006)*(hash(id+7.)-.3);
 vec2 suv=vec2(1.-SCREEN_UV.x,SCREEN_UV.y)+bend*near*.55;
 vec2 px=1./vec2(textureSize(reflection,0));
 vec3 street=(texture(reflection,suv+px*vec2(.4,.2)).rgb+texture(reflection,suv+px*vec2(-.4,-.2)).rgb)*.5;
 street=mix(vec3(.05,.10,.17),street,live);
 float gloss=mix(.42,.93,pow(1.-face,2.));
 // Behind the coating, some floors are still at work.
 float tenant=hash(vec2(floor(g.x/5.+id.y*.37),id.y+3.));
 vec2 slip=vec2(0.,ray.y/max(face,.15));
 float up=(.93-uv.y)*bay.y/max(slip.y,.01);
 float room=.10+step(up,8.)*(.16+.75*band(up/2.4,.15))*near;
 vec3 inside=mix(vec3(1.,.72,.42),vec3(.75,.88,1.),step(.5,fract(tenant*31.)))*room*step(tenant,.20)*(.6+.6*hash(id+13.))*step(.34,uv.y);
 inside=mix(inside,vec3(.03),1.-near);
 // Spandrel glass between floors reflects less; anodised mullions and transoms stand in front.
 float spandrel=band(g.y,.30);
 vec3 c=street*vec3(.74,.86,.94)*gloss*mix(1.,.62,spandrel)+inside*(1.-gloss)*.9+vec3(.004,.009,.015);
 float bar=max(band(g.x+.018,.036),max(band(g.y+.012,.024),band(g.y-.29,.018)));
 c=mix(c,vec3(.018,.023,.031)+street*.10,bar);
 ALBEDO=c;
}
