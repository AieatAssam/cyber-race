shader_type spatial;
// Glacier interior. The walls are shaded as deep ice: a glassy scalloped surface over a
// body that glows from inside. Two inner layers (fracture veins, bubbles) are sampled at
// view-parallax depth so they slide behind the surface; light buried in the ice
// (COLOR.g cold lamps and aurora through thin roofs, COLOR.r furnace heat near the
// breakthrough) blooms through as emission. COLOR.b = frost and drifted snow.
uniform vec3 deep:source_color=vec3(.01,.1,.22);
uniform vec3 glow_cold:source_color=vec3(.25,.85,1.);
uniform vec3 glow_sky:source_color=vec3(.2,1.,.6);
uniform vec3 glow_hot:source_color=vec3(1.,.42,.06);
uniform float lamp=1.;
uniform sampler2D rock_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform bool slab=false;
varying vec3 wp;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
 if(slab) COLOR=vec4(0.,.33,0.,.07);
}
float h31(vec3 p){return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453);}
float vn3(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(mix(h31(i),h31(i+vec3(1,0,0)),f.x),mix(h31(i+vec3(0,1,0)),h31(i+vec3(1,1,0)),f.x),f.y),
  mix(mix(h31(i+vec3(0,0,1)),h31(i+vec3(1,0,1)),f.x),mix(h31(i+vec3(0,1,1)),h31(i+vec3(1,1,1)),f.x),f.y),f.z);}
float fbm3(vec3 p){return vn3(p)*.55+vn3(p*2.03+5.1)*.3+vn3(p*4.1+1.7)*.15;}
float veins(vec3 p){float a=abs(vn3(p)-.5),b=abs(vn3(p*1.9+11.)-.5);return (smoothstep(.018,.0,a)+.5*smoothstep(.012,.0,b))*smoothstep(.45,.7,vn3(p*.37+3.));}
void fragment(){
 vec3 n=normalize(wn);
 vec3 vw=normalize((INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);
 // Scalloped, wind-polished surface: bump from screen derivatives of a height field.
 float h=fbm3(wp*.55)*.7+vn3(wp*2.4)*.2+vn3(wp*7.)*.06;
 // Erosion exposes scanned basalt in irregular shelves under the ice.
 float rock=0.;
 vec3 stone=vec3(0.);
 float wet=0.;
 if(COLOR.r>0.){
  vec3 w=pow(abs(n),vec3(4.)); w/=w.x+w.y+w.z;
  stone=texture(rock_a,wp.zy*.09).rgb*w.x+texture(rock_a,wp.xz*.09).rgb*w.y+texture(rock_a,wp.xy*.09).rgb*w.z;
  rock=smoothstep(.10,.58,COLOR.r+(h-.46)*.6-n.y*.09);
  wet=smoothstep(.04,.34,COLOR.r)*(1.-smoothstep(.56,.97,COLOR.r));
  h+=rock*dot(stone,vec3(.32));
 }
 vec3 dpx=dFdx(VERTEX),dpy=dFdy(VERTEX);
 vec3 r1=cross(dpy,NORMAL),r2=cross(NORMAL,dpx);
 float det=dot(dpx,r1);
 vec3 gr=sign(det)*(dFdx(h)*r1+dFdy(h)*r2);
 NORMAL=normalize(abs(det)*NORMAL-1.6*gr);
 float fr=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
 // Inner layers behind the surface.
 vec3 p1=wp-vw*1.2, p2=wp-vw*4.;
 float v1=veins(p1*.35);
 float v2=veins(p2*.16);
 float bub=smoothstep(.78,.9,vn3(p1*3.1))*.6;
 float body=fbm3(p2*.09);
 float fold=wp.y+fbm3(wp*.056)*12.+h*.6;
 float strata=.5+.5*sin(fold*1.3);
 float silt=smoothstep(.82,.99,sin(fold*3.4))*smoothstep(.3,.7,body);
 float frost=clamp(COLOR.b+smoothstep(.55,.9,n.y)*.8,0.,1.)*smoothstep(.35,.6,vn3(wp*.7)+n.y*.4);
 // Depth varies: deep navy pockets where the wall is thick, pale thin sections that pass light.
 float pocket=smoothstep(.36,.62,fbm3(p2*.05+7.));
 float thin=smoothstep(.6,.8,fbm3(wp*.045+13.))*pocket;
 vec3 base=mix(deep,vec3(.08,.32,.5),body*.7+strata*.15)*mix(.22,1.,pocket);
 base=mix(base,vec3(.25,.6,.75),thin*.5);
 base*=1.-.32*silt;
 ALBEDO=mix(base,vec3(.78,.88,.95),frost*.85);
 ROUGHNESS=mix(.06+.1*h,.7,frost);
 SPECULAR=.85;
 float through=(.35+.65*body)*mix(.25,1.,pocket)+thin*.6;
 vec3 e=base*(.1+.25*through)*lamp;
 e+=glow_cold*COLOR.g*COLOR.g*(1.3*through+.9*v2+1.2*v1+bub)*lamp;
 e+=glow_cold*thin*.3*lamp;
 // Lamps frozen into the ice, seen through 6 m of it: parallax puts them behind the surface.
 vec3 lq=(wp-vw*6.)/26.; vec3 ci=floor(lq);
 vec3 lo=fract(lq)-.5-(vec3(h31(ci+1.),h31(ci+2.),h31(ci+3.))-.5)*.5;
 float ll=step(.7,h31(ci))*exp(-dot(lo,lo)*46.);
 e+=mix(glow_cold,vec3(.9,.97,1.),.4)*ll*3.2*lamp*(1.-COLOR.r);
 e+=glow_sky*COLOR.a*(.55*through+.3*v2);
 float hot=COLOR.r*COLOR.r;
 e+=glow_hot*hot*(2.6*through*through+1.5*v2+2.*v1)*(.85+.15*sin(TIME*3.+wp.z*.2));
 e+=mix(glow_cold,glow_hot,clamp(hot*2.,0.,1.))*fr*(.12+COLOR.g*.5+hot*1.5);
 if(slab){
  // Clouded fracture planes under the skin and white rime on exposed ledges.
  float split=clamp(v1*.65+v2*.35+silt*.23,0.,1.);
  float rind=smoothstep(.28,.9,n.y+(h-.45)*.7);
  ALBEDO=mix(base*1.45,vec3(.66,.83,.93),max(rind,split));
  ROUGHNESS=mix(.16,.68,max(rind,split));
  e=base*(.19+.45*through)+glow_cold*(.085*fr+.13*split+.07*rind);
 }
 ALBEDO=mix(ALBEDO,stone*vec3(.25,.26,.29)*(1.-wet*.48),rock);
 ROUGHNESS=mix(ROUGHNESS,mix(.72,.16,wet),rock);
 vec3 bounce=mix(glow_cold,glow_hot,hot)*stone*(.12+.46*hot+.25*fr);
 EMISSION=mix(e*(1.-frost*.7),bounce,rock);
}
