// The storm swell, shared by the sea (ocean_sea) and the spray torn off it (spindrift).
const vec3 HORIZON=vec3(.088,.110,.120); // the sky just above the sea
const vec2 WIND=vec2(.9439,.3304);
// Crests stop short of the deck (13 m+): rounded over from 4 m up, never cut flat.
float cap(float h){return h<4.?h:4.+(h-4.)/(1.+(h-4.)/5.);}
// One swell's slope and height at a pixel; the grid is too coarse to carry them.
void swell(vec2 p,vec2 d,float len,float amp,float t,inout vec2 slope,inout float height){
 float k=6.2831/len; d=normalize(d); float f=k*dot(d,p)-sqrt(9.8*k)*t;
 slope+=d*amp*k*cos(f); height+=amp*sin(f);
}
void swells(vec2 p,float t,inout vec2 slope,inout float height){
 swell(p,vec2(1.,.35),118.,6.6,t,slope,height);
 swell(p,vec2(.8,-.5),61.,2.6,t,slope,height);
 swell(p,vec2(.94,-.12),83.,2.,t,slope,height);
}
