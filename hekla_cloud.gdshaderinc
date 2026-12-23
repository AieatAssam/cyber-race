// The summit's cloud sea, shared by the sky (far), the billow mesh and the skirts of the mountain (near).
// hekla_cloud.png: R height, G moonlit, B open sky, A fine detail.
uniform sampler2D cloud_map:repeat_enable,filter_linear_mipmap;
uniform float deck=240.;     // height of the billows' foot
uniform float ember=0.;      // eruption glow low in the sky
uniform vec3 peak=vec3(0.,300.,-6000.); // foot of the erupting volcano's axis, at the cloud tops
uniform vec3 crater=vec3(0.);  // the crater under the jump
const float RELIEF=170.;
const vec2 DRIFT=vec2(6.,2.5);
vec4 cloud_at(vec2 p,float t,float lod){return textureLod(cloud_map,(p+DRIFT*t)/3600.,lod);}
// Light on the billow at p, tt metres from the lens.
vec3 cloud_light(vec4 s,vec2 p,float t,float lod,float tt,float green){
 float close=exp(-tt*.0011);
 float fine=textureLod(cloud_map,(p+DRIFT*t*2.6)/520.,lod+2.).a+.6*textureLod(cloud_map,(p+DRIFT*t*3.)/190.,lod+3.).a-.8;
 float sun=s.g*(1.+fine*.8*close),open=s.b*(1.+fine*.45*close);
 vec3 c=vec3(.42,.51,.63)*sun*1.15+(vec3(.024,.037,.055)+vec3(.009,.066,.049)*green)*open;
 // Eruption light catches the heads round the crater and at the foot of the far volcano.
 c+=vec3(1.,.34,.07)*ember*open*open*(1.1*exp(-length(p-crater.xz)/260.)+.9*exp(-length(p-peak.xz)/1700.));
 return mix(c,vec3(.03,.05,.08),(1.-exp(-tt*.00020))*.8);
}
