shader_type spatial;
// Glacier ice: crevasse walls, caves and slabs. The surface is cupped by melt and wind (hekla_ice.png,
// tools/hekla_surfaces.py) and laid on from three sides so nothing smears. Fracture planes sit behind it
// at view-parallax depth, and light in the ice (COLOR.g cold lamps, COLOR.a daylight or aurora through thin
// ice, COLOR.r furnace heat near the breakthrough) comes through as emission. COLOR.b = frost and snow.
uniform vec3 glow_cold:source_color=vec3(.25,.85,1.);
uniform vec3 glow_sky:source_color=vec3(.30,.86,.80);
uniform vec3 glow_hot:source_color=vec3(1.,.42,.06);
uniform float lamp=1.;
uniform sampler2D ice_map:repeat_enable,filter_linear_mipmap_anisotropic; // RG normal, B height, A fractures
uniform sampler2D rock_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform bool slab=false;
uniform float ash=.35; // how strongly eruption layers are written in the ice
varying vec3 wp;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
 if(slab) COLOR=vec4(0.,.33,0.,.07);
}
float h31(vec3 p){p=fract(p*.1031);p+=dot(p,p.zyx+31.32);return fract((p.x+p.y)*p.z);}
float vn3(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(mix(h31(i),h31(i+vec3(1,0,0)),f.x),mix(h31(i+vec3(0,1,0)),h31(i+vec3(1,1,0)),f.x),f.y),
  mix(mix(h31(i+vec3(0,0,1)),h31(i+vec3(1,0,1)),f.x),mix(h31(i+vec3(0,1,1)),h31(i+vec3(1,1,1)),f.x),f.y),f.z);}
// Three-sided lookup: world-space lean of the normal, height and fractures.
vec2 faces(vec3 p,vec3 w,out vec3 lean){
 vec4 x=texture(ice_map,p.zy),y=texture(ice_map,p.xz+.37),z=texture(ice_map,p.xy+.71);
 vec2 a=(x.xy*2.-1.)*vec2(1.,-1.),b=(y.xy*2.-1.)*vec2(1.,-1.),c=(z.xy*2.-1.)*vec2(1.,-1.);
 lean=vec3(0.,a.y,a.x)*w.x+vec3(b.x,0.,b.y)*w.y+vec3(c.x,c.y,0.)*w.z;
 return x.ba*w.x+y.ba*w.y+z.ba*w.z;
}
void fragment(){
 vec3 n=normalize(wn);
 vec3 vw=normalize((INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);
 vec3 w=pow(abs(n),vec3(5.)); w/=w.x+w.y+w.z;
 vec3 l1,l2,l3;
 vec2 big=faces(wp*.062,w,l1);
 vec2 fine=faces(wp*.21,w,l2);
 vec2 deep=faces((wp-vw*2.6)*.043,w,l3);
 float body=vn3(wp*.055+7.)*.6+vn3(wp*.17+3.)*.4;
 float h=big.x*.8+fine.x*.25;
 // Furnace end: erosion exposes scanned basalt in irregular shelves under the ice.
 float rock=0.,wet=0.;
 vec3 stone=vec3(0.);
 if(COLOR.r>0.){
  stone=texture(rock_a,wp.zy*.09).rgb*w.x+texture(rock_a,wp.xz*.09).rgb*w.y+texture(rock_a,wp.xy*.09).rgb*w.z;
  rock=smoothstep(.10,.58,COLOR.r+(body-.46)*.6-n.y*.09);
  wet=smoothstep(.04,.34,COLOR.r)*(1.-smoothstep(.56,.97,COLOR.r));
 }
 vec3 wn2=normalize(n+(l1*1.05+l2*.42)*(1.-rock*.6));
 float grain=smoothstep(.015,.14,length(fwidth(wp))); // relief finer than a pixel becomes roughness, not sparkle
 NORMAL=normalize((VIEW_MATRIX*vec4(wn2,0.)).xyz);
 float fr=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),4.);
 // Layers of ash laid down by old eruptions, tilted and folded by the flow.
 float bed=wp.y+(vn3(wp*vec3(.017,.02,.017))-.5)*15.+(wp.x+wp.z)*.04+(big.x-.4)*.5;
 float layer=.95*smoothstep(.50,.66,vn3(vec3(bed*.31,wp.xz*.012)))+.55*smoothstep(.55,.75,vn3(vec3(bed*1.7+40.,wp.xz*.02)));
 layer=clamp(layer,0.,1.)*ash*(.5+.7*fine.x)*(.35+.9*body);
 // Clear blue ice is dark where it is thick; cusps, fractures and bubbly bands scatter pale.
 float cusp=smoothstep(.34,.85,big.x);
 float split=clamp(big.y*.7+fine.y*.22,0.,1.);
 float pale=clamp(.75*smoothstep(.42,.78,body)+.32*cusp+.55*split,0.,1.);
 vec3 base=mix(vec3(.006,.052,.14),vec3(.035,.25,.47),smoothstep(.0,.45,pale));
 base=mix(base,vec3(.42,.70,.84),smoothstep(.45,1.,pale)*.75);
 base=mix(base,vec3(.035,.04,.046),min(layer,.9));
 float frost=clamp(COLOR.b+smoothstep(.45,.8,wn2.y)*.9,0.,1.)*smoothstep(.3,.55,fine.x*.5+body*.6+n.y*.3+COLOR.b*.3);
 ALBEDO=mix(base,vec3(.72,.82,.90),frost*.9);
 ROUGHNESS=mix(.17+.18*split+.3*layer+.22*grain,.75,frost);
 SPECULAR=.62;
 float through=(.16+.55*pale+.45*deep.y+.25*deep.x)*(1.-.85*min(layer,1.));
 vec3 e=base*(.10+.30*through)*lamp;
 vec3 tint=mix(vec3(.05,.42,.95),vec3(1.),pale*.55); // long paths through ice leave only blue
 e+=glow_cold*tint*COLOR.g*COLOR.g*1.35*through*lamp;
 e+=glow_sky*tint*COLOR.a*through*.9;
 float hot=COLOR.r*COLOR.r;
 e+=glow_hot*hot*(2.4*through*through+1.6*deep.y)*(.85+.15*sin(TIME*3.+wp.z*.2));
 e+=mix(glow_cold,glow_hot,clamp(hot*2.,0.,1.))*fr*(.05+COLOR.g*.25+hot*1.5);
 if(slab){
  // Free-standing slabs: white rime on the ledges, light caught in the split planes.
  float rind=smoothstep(.28,.9,wn2.y+(h-.45)*.5);
  ALBEDO=mix(base*1.3,vec3(.66,.80,.90),max(rind,split*.5));
  ROUGHNESS=mix(.18,.72,max(rind,split*.6));
  e=base*(.10+.34*through)+glow_cold*tint*(.05*fr+.08*split+.03*rind);
 }
 ALBEDO=mix(ALBEDO,stone*vec3(.25,.26,.29)*(1.-wet*.48),rock);
 ROUGHNESS=mix(ROUGHNESS,mix(.72,.16,wet),rock);
 vec3 bounce=mix(glow_cold,glow_hot,hot)*stone*(.12+.46*hot+.25*fr);
 EMISSION=mix(e*(1.-frost*.8),bounce,rock);
}
