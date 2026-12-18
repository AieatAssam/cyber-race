shader_type spatial;
render_mode cull_disabled;
// Open sea. Gerstner swell scaled by `storm` (1 on the sea wall, ~.1 by the floating
// city), crest foam and streaks. Seen from below (the deep) it is the bright, rippling
// underside of the surface. Opaque: no alpha pass.
uniform float storm=1.;
uniform float flash=0.;
uniform float sunny=0.;
uniform vec3 sun_dir=vec3(.35,.62,-.7);
uniform vec2 cut_a=vec2(1e6);
uniform vec2 cut_b=vec2(1e6);
uniform sampler2D cau:source_color,repeat_enable,filter_linear_mipmap;
uniform vec3 deep:source_color=vec3(.008,.05,.045);
uniform vec3 shallow:source_color=vec3(.05,.2,.16);
uniform vec3 calm_deep:source_color=vec3(.0,.22,.38);
uniform vec3 calm_shallow:source_color=vec3(.0,.62,.68);
varying vec3 wp;
varying float crest;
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
 o+=wave(w.xz,vec2(-.6,.8),17.,.35*a,t,tan,bin);
 float fade=1.-smoothstep(300.,780.,length(w.xz-(INV_VIEW_MATRIX[3].xz)));
 o*=fade;
 // Cap crests 11 m above the world surface so a surge never reaches the deck (13 m+),
 // but the big swells still roll up into view just past the deck edge.
 float wy=MODEL_MATRIX[3].y+o.y; if(wy>11.) o.y-=(wy-11.)*.7;
 VERTEX+=o;
 crest=clamp(o.y/(9.*storm+.5),0.,1.)*fade;
 NORMAL=normalize(cross(bin,tan));
 wp=w+o;
}
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
void fragment(){
 float t=TIME;
 vec2 p=wp.xz;
 vec2 ab=cut_b-cut_a; float h=clamp(dot(p-cut_a,ab)/dot(ab,ab),0.,1.);
 if(length(p-cut_a-ab*h)<9.5) discard;
 float n=vn(p*.18+t*.25)+.5*vn(p*.55-t*.4)+.25*vn(p*1.7+t*.9);
 float n2=vn(p*.06+vec2(t*.05,0.));
 if(FRONT_FACING){
  vec3 b=mix(mix(calm_deep,deep,storm),mix(calm_shallow,shallow,storm),crest*.8+.2*n);
  // White caps on every crest, torn streaks down the backs of the swells.
  // Crest foam is broken into lace so capped swell tops never read as solid white hills.
  float lace=smoothstep(.42,.7,vn(p*.9+vec2(t*.5,-t*.3))*.55+vn(p*2.6-t*.8)*.25+n*.2);
  float foam=storm*smoothstep(.55,.75,crest+.3*n-.1)*lace+storm*.4*smoothstep(.7,.8,n2*.6+n*.35);
  foam+=(1.-storm)*.05*smoothstep(.9,1.3,n);
  float calm=1.-smoothstep(.15,.4,storm);
  float cz=pow(vn(p*.7+t*.4)*vn(p*1.3-t*.5),1.2);
  vec3 sand=vec3(.55,.78,.72)+vec3(.35,.4,.3)*smoothstep(.25,.6,cz);
  float view=pow(clamp(dot(NORMAL,VIEW),0.,1.),.7);
  b=mix(b,mix(b,sand,.55*view),calm*smoothstep(-40.,-5.,0.)*(.6+.4*sunny));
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
  float e=.35;
  vec2 q1=p*.5+vec2(t*.55,t*.2), q2=p*1.6-vec2(t*.9,-t*.6), q3=p*4.5+vec2(t*1.7,t*1.3);
  vec2 g=vec2(vn(q1+vec2(e,0.))-vn(q1-vec2(e,0.)),vn(q1+vec2(0.,e))-vn(q1-vec2(0.,e)))*.9
   +vec2(vn(q2+vec2(e,0.))-vn(q2-vec2(e,0.)),vn(q2+vec2(0.,e))-vn(q2-vec2(0.,e)))*.5
   +vec2(vn(q3+vec2(e,0.))-vn(q3-vec2(e,0.)),vn(q3+vec2(0.,e))-vn(q3-vec2(0.,e)))*.25;
  vec3 nu=normalize(gn+vec3(g.x,0.,g.y)*.22);
  vec2 g1=vec2(vn(q1+vec2(e,0.))-vn(q1-vec2(e,0.)),vn(q1+vec2(0.,e))-vn(q1-vec2(0.,e)));
  float cw0=dot(V,normalize(gn+vec3(g1.x,0.,g1.y)*.12));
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
  sky*=(.35+1.1*clamp(.5+lens_*2.2,0.,1.))*mix(1.,.62,storm);
  sky+=vec3(.75,.95,1.)*pow(cw,1.5)*.55;
  float spk=smoothstep(.82,.97,vn(q3*1.7+vec2(t*3.,-t*2.)))*smoothstep(.7,.9,cw0);
  sky+=vec3(1.,.97,.9)*spk*2.5;
  sky*=1.-.3*storm*smoothstep(.4,.7,vn(r.xz/max(r.y,.2)*2.+vec2(t*.15,0.)));
  float rim=smoothstep(.635,.66,cw0)*(1.-smoothstep(.665,.69,cw0));
  vec3 rr=reflect(V,nu);
  vec3 tir=mix(vec3(.0,.07,.08),vec3(.03,.2,.21),smoothstep(-.9,-.2,rr.y))*(.8+.6*dot(g,vec2(.7)));
  tir+=vec3(.05,.3,.28)*cw*.35;
  vec3 c=mix(tir,sky,win)+rim*vec3(.55,.9,.95)*.9;
  float depth=smoothstep(-6.,-48.,CAMERA_POSITION_WORLD.y);
  ALBEDO=vec3(0.);
  float far=1.-exp(-length(wp-CAMERA_POSITION_WORLD)*.012);
  c=mix(c,vec3(.02,.13,.15),far*(1.-win*.5));
  EMISSION=mix(c,vec3(.0,.05,.08)*(.6+cw*.4),depth*.85)*mix(1.,.45,depth);
  ROUGHNESS=1.;
 }
}
