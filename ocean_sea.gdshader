shader_type spatial;
render_mode cull_disabled;
// Open sea. Gerstner swell scaled by `storm` (1 on the sea wall, ~.1 by the floating
// city). The storm is drawn from photographs of force 9 to 11: near-black water, thin foam
// drawn out along the wind, breaking crests that leave a torn web behind them. Seen from
// below (the deep) it is the bright, rippling underside of the surface. Opaque: no alpha pass.
uniform float storm=1.;
uniform float flash=0.;
uniform float sunny=0.;
uniform vec3 sun_dir=vec3(.35,.62,-.7);
uniform vec2 cut_a=vec2(1e6);
uniform vec2 cut_b=vec2(1e6);
uniform sampler2D cau:source_color,repeat_enable,filter_linear_mipmap;
// tools/ocean_water.py: chop RG slope along and across the wind; foam R lace, G bubbles, B patches.
uniform sampler2D chop:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D foam_tex:repeat_enable,filter_linear_mipmap_anisotropic;
// The scene fog under water, so the surface and everything else fade to the same colour.
uniform vec3 water:source_color=vec3(.02,.2,.24);
uniform float thick=.019;
uniform vec3 deep:source_color=vec3(.008,.05,.045);
uniform vec3 shallow:source_color=vec3(.05,.2,.16);
uniform vec3 calm_deep:source_color=vec3(.0,.22,.38);
uniform vec3 calm_shallow:source_color=vec3(.0,.62,.68);
varying vec3 wp;
varying float crest;
varying vec2 still; // where the water was before the swell moved it
const vec2 WIND=vec2(.9439,.3304);
vec3 wave(vec2 p,vec2 d,float len,float amp,float t,inout vec3 tan,inout vec3 bin){
 float k=6.2831/len; float c=sqrt(9.8/k); d=normalize(d);
 float f=k*(dot(d,p)-c*t); float q=.55;
 tan+=vec3(-d.x*d.x*q*sin(f)*k*amp,d.x*amp*k*cos(f),-d.x*d.y*q*sin(f)*k*amp);
 bin+=vec3(-d.x*d.y*q*sin(f)*k*amp,d.y*amp*k*cos(f),-d.y*d.y*q*sin(f)*k*amp);
 return vec3(d.x*q*amp*cos(f),amp*sin(f),d.y*q*amp*cos(f));
}
void vertex(){
 vec3 w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 vec3 tan=vec3(1.,0.,0.),bin=vec3(0.,0.,1.);
 float a=mix(.25,1.,storm); float t=TIME;
 vec3 o=wave(w.xz,vec2(1.,.35),118.,10.*storm+.15,t,tan,bin);
 o+=wave(w.xz,vec2(.8,-.5),61.,4.*storm+.1,t,tan,bin);
 o+=wave(w.xz,vec2(.3,1.),33.,.9*a,t,tan,bin);
 o+=wave(w.xz,vec2(.94,-.12),83.,2.6*storm,t,tan,bin);
 float fade=1.-smoothstep(300.,780.,length(w.xz-(INV_VIEW_MATRIX[3].xz)));
 o*=fade;
 // Cap crests 11 m above the world surface so a surge never reaches the deck (13 m+),
 // but the big swells still roll up into view just past the deck edge.
 float wy=MODEL_MATRIX[3].y+o.y; if(wy>11.) o.y-=(wy-11.)*.7;
 VERTEX+=o;
 crest=clamp(o.y/(9.*storm+.5),0.,1.)*fade;
 NORMAL=normalize(cross(bin,tan));
 wp=w+o;
 still=w.xz;
}
// One swell's slope and height at a pixel; the grid is too coarse to carry them.
void swell(vec2 p,vec2 d,float len,float amp,float t,inout vec2 slope,inout float height){
 float k=6.2831/len; d=normalize(d); float f=k*dot(d,p)-sqrt(9.8*k)*t;
 slope+=d*amp*k*cos(f); height+=amp*sin(f);
}
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
void fragment(){
 float t=TIME;
 vec2 p=wp.xz;
 vec2 ab=cut_b-cut_a; float h=clamp(dot(p-cut_a,ab)/dot(ab,ab),0.,1.);
 if(length(p-cut_a-ab*h)<14.6) discard;
 if(FRONT_FACING&&storm>.5){
  float dist=length(wp-CAMERA_POSITION_WORLD);
  float fade=1.-smoothstep(300.,780.,length(still-CAMERA_POSITION_WORLD.xz));
  vec2 slope=vec2(0.); float height=0.;
  swell(still,vec2(1.,.35),118.,10.*storm,t,slope,height);
  swell(still,vec2(.8,-.5),61.,4.*storm,t,slope,height);
  swell(still,vec2(.94,-.12),83.,2.6*storm,t,slope,height);
  swell(still,vec2(.3,1.),33.,.9,t,slope,height);
  slope*=fade; float high=clamp(height/15.,-1.,1.)*fade;
  // Wind frame: x downwind, y across.
  vec2 q=vec2(dot(still,WIND),dot(still,vec2(-WIND.y,WIND.x)));
  vec2 c1=texture(chop,(q-vec2(t*5.,0.))/61.).rg-.5,c2=texture(chop,(q*mat2(vec2(.97,.24),vec2(-.24,.97))-vec2(t*2.6,0.))/17.).rg-.5;
  vec2 cs=(c1*1.1+c2*.8)*(.75+.5*max(high,0.));
  slope+=WIND*cs.x+vec2(-WIND.y,WIND.x)*cs.y;
  // Crests break in groups that travel with the swell. `past` runs 0..tau from the crest back.
  float past=mod(1.5708-6.2831/118.*dot(still,WIND)+sqrt(9.8*6.2831/118.)*t,6.2831);
  float group=smoothstep(.42,.8,texture(foam_tex,(q-vec2(t*6.8,0.))/vec2(610.,430.)).b);
  float cap=group*max(exp(-past*2.6),smoothstep(5.75,6.28,past))*fade;
  float trail=(.35+.65*group)*exp(-past*.55)*fade;
  // Streaks drawn out along the wind; the web torn open behind a breaker is rounder.
  vec2 drift=vec2(t*.9,0.);
  float lace=texture(foam_tex,(q-drift)/vec2(142.,31.)).r;
  float web=texture(foam_tex,(q-drift).yx/vec2(37.,52.)+.31).r;
  lace=mix(lace,max(lace*.85,web),clamp(cap*1.4+trail*.45,0.,1.));
  float cover=.13+.16*texture(foam_tex,q/vec2(900.,330.)+.17).b+.18*trail+.62*cap+.14*smoothstep(.35,.9,high);
  // Too far to see the threads: the threshold widens until foam is only a tone.
  float wide=.15+.4*(1.-exp(-dist/420.));
  float foam=smoothstep(1.-cover-wide*.6,1.-cover+wide,lace);
  // Thick where the threads meet, a thin grey film between them.
  float thickness=smoothstep(1.-cover,1.,lace);
  float bubbles=texture(foam_tex,(q-drift)/6.3).g;
  // Spindrift: spray torn off the tops and carried downwind.
  float drifted=smoothstep(.62,1.,texture(foam_tex,(q-vec2(t*21.,0.))/vec2(96.,13.)).r)*smoothstep(.4,1.,high)*(.25+.75*group);
  foam=clamp(foam*(.14+.86*thickness)*(.7+.6*bubbles)*1.25+.4*drifted,0.,1.);
  vec3 body=deep*.75+vec3(.012,.085,.068)*pow(clamp(high,0.,1.),2.)*(1.+1.5*cap);
  ALBEDO=mix(body,vec3(.68,.735,.74),foam);
  ROUGHNESS=mix(.13+.22*(1.-exp(-dist/260.)),.95,foam);
  SPECULAR=mix(.5,.15,foam);
  NORMAL=normalize((VIEW_MATRIX*vec4(-slope.x,1.,-slope.y,0.)).xyz);
  EMISSION=vec3(.55,.65,.8)*flash*(.06+.5*foam+.25*max(high,0.));
 } else if(FRONT_FACING){
  float n=vn(p*.18+t*.25)+.5*vn(p*.55-t*.4)+.25*vn(p*1.7+t*.9);
  vec3 b=mix(mix(calm_deep,deep,storm),mix(calm_shallow,shallow,storm),crest*.8+.2*n);
  float foam=(1.-storm)*.05*smoothstep(.9,1.3,n);
  float calm=1.-smoothstep(.15,.4,storm);
  float cz=pow(vn(p*.7+t*.4)*vn(p*1.3-t*.5),1.2);
  vec3 sand=vec3(.16,.5,.5)+vec3(.3,.36,.3)*smoothstep(.3,.7,cz);
  float view=pow(clamp(dot(NORMAL,VIEW),0.,1.),.7);
  b=mix(b,mix(b,sand,.5*view),calm*smoothstep(-40.,-5.,0.)*(.6+.4*sunny));
  ALBEDO=mix(b,vec3(.86,.9,.92),clamp(foam,0.,1.));
  ROUGHNESS=mix(.03,.5,foam)+.08*storm;
  METALLIC=0.;
  // Storm: less grazing sky glare so the swells read dark and heavy, not pale.
  SPECULAR=mix(.6,.22,storm);
  ALBEDO*=mix(1.,.55,storm*(1.-crest)*(1.-clamp(foam,0.,1.)));
  vec3 nn=vec3((n-.9)*.5,1.,(vn(p*.3-t*.3)-.5)*.5);
  NORMAL=normalize(mix(NORMAL,(VIEW_MATRIX*vec4(normalize(nn),0.)).xyz,.35));
  BACKLIGHT=vec3(.0,.08,.07)*crest;
  EMISSION=vec3(.55,.65,.8)*flash*(.25+crest*1.2)*storm;
 } else {
  // The underside, seen from the deep. Snell's window: a disc (97 deg cone) straight overhead
  // where the refracted sky and sun glitter come through, its edge wobbling with the ripples.
  // Outside it, total internal reflection: a darker teal mirror of the lit deep, with a
  // moving caustic web. Fine wave normals at three scales. Fades to blue-black with depth.
  vec3 V=normalize(wp-CAMERA_POSITION_WORLD);
  vec3 gn=-(INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz; // geometric swell normal, facing down
  gn=normalize(vec3(-gn.x,abs(gn.y),-gn.z));
  // Three sizes of wind ripple crossing each other.
  vec2 g1=texture(chop,(p+vec2(t*2.2,t*.8))/67.).rg-.5;
  vec2 g=g1*1.5+(texture(chop,(p.yx-vec2(t*1.3,t*1.9))/23.).gr-.5)*1.2+(texture(chop,(p+vec2(-t*1.1,t*.9))/8.).rg-.5)*.7;
  vec3 nu=normalize(gn+vec3(g.x,0.,g.y)*.22);
  float cw0=dot(V,normalize(gn+vec3(g1.x,0.,g1.y)*.22));
  float ct=dot(V,nu);
  float win=smoothstep(.64,.68,cw0);
  vec3 r=normalize(refract(V,-nu,1./1.33)+vec3(0.,.001,0.));
  float cw=texture(cau,p/24.).g;
  vec3 sky=mix(vec3(.45,.75,.95),vec3(.42,.5,.58),storm);
  sky=mix(sky,mix(vec3(.85,.95,1.),vec3(.62,.68,.74),storm),smoothstep(.2,1.,r.y));
  float sd=max(dot(r,normalize(sun_dir)),0.);
  float glit=pow(sd,700.)*40.+pow(sd,40.)*1.2;
  sky+=vec3(1.,.96,.86)*glit*(1.-storm*.6);
  sky+=vec3(.8,.85,1.)*flash*2.2;
  // Brighter in the middle of the window, dimming toward its edge (Fresnel), bright rim.
  sky*=mix(.55,1.25,smoothstep(.66,.95,cw0));
  // Ripples inside the window: refracted brightness swings with the fine normals, bright
  // focusing lines and dancing sparkles; storm cloud bands slide across.
  float lens_=dot(g,vec2(.8,.6));
  sky*=(.72+.5*smoothstep(-.45,.45,lens_))*mix(1.,.62,storm);
  sky+=vec3(.75,.95,1.)*pow(cw,1.5)*.55;
  float spk=smoothstep(.82,.97,vn(p*7.6+vec2(t*5.9,t*.2)))*smoothstep(.7,.9,cw0);
  sky+=vec3(1.,.97,.9)*spk*2.5;
  sky*=1.-.3*storm*smoothstep(0.,1.,vn(r.xz/max(r.y,.2)*2.+vec2(t*.15,0.)));
  float rim=smoothstep(.635,.66,cw0)*(1.-smoothstep(.665,.69,cw0));
  vec3 rr=reflect(V,nu);
  vec3 tir=mix(vec3(.0,.07,.08),vec3(.03,.2,.21),smoothstep(-.9,-.2,rr.y))*(.8+.6*dot(g,vec2(.7)));
  tir+=vec3(.05,.3,.28)*cw*.35;
  vec3 c=mix(tir,sky,win)+rim*vec3(.55,.9,.95)*.4;
  float depth=smoothstep(-6.,-48.,CAMERA_POSITION_WORLD.y);
  ALBEDO=vec3(0.);
  c=mix(c,vec3(.0,.05,.08)*(.6+cw*.4),depth*.85)*mix(1.,.45,depth);
  EMISSION=mix(water,c,exp(-length(wp-CAMERA_POSITION_WORLD)*thick));
  ROUGHNESS=1.;
  SPECULAR=0.; // or the headlamps paint a white disc on it
 }
}
