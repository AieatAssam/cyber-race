shader_type spatial;
// Basalt: foundry cavern, magma tube, vent, crater and every loose rock. The scan is laid on from three sides,
// so no texture poles or smears. COLOR.r = heat in the cracks, COLOR.g = lava light near a flow,
// COLOR.b = ash and snow dusting.
uniform sampler2D rock_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform vec3 hot:source_color=vec3(1.,.3,.04);
uniform float surge=1.;
uniform float strata=0.;   // vent: bedding lines level in the world, so the climb reads as vertical
uniform bool shelf=false;
uniform bool loose=false;  // kit rocks carry no vertex colour
uniform float dust=0.;     // snow on loose rock
uniform float lava_y=-1e4; // melt surface below: lights undersides and lower faces, fading with height
uniform float lava_h=26.;
uniform float glare=1.;    // the hot orange just above it
varying vec3 wp;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
 if(shelf) COLOR=vec4(.35,.67,0.,1.)*(1.-smoothstep(0.,15.,VERTEX.y)*.82);
 if(loose) COLOR=vec4(0.,0.,dust,1.);
}
float h31(vec3 p){p=fract(p*.1031);p+=dot(p,p.zyx+31.32);return fract((p.x+p.y)*p.z);}
float vn3(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(mix(h31(i),h31(i+vec3(1,0,0)),f.x),mix(h31(i+vec3(0,1,0)),h31(i+vec3(1,1,0)),f.x),f.y),
  mix(mix(h31(i+vec3(0,0,1)),h31(i+vec3(1,0,1)),f.x),mix(h31(i+vec3(0,1,1)),h31(i+vec3(1,1,1)),f.x),f.y),f.z);}
void fragment(){
 vec3 n=normalize(wn);
 vec3 w=pow(abs(n),vec3(4.)); w/=w.x+w.y+w.z;
 float sc=loose?.13:.047;
 vec3 a=texture(rock_a,wp.zy*sc).rgb*w.x+texture(rock_a,wp.xz*sc).rgb*w.y+texture(rock_a,wp.xy*sc).rgb*w.z;
 vec2 tx=texture(rock_n,wp.zy*sc).xy*2.-1.,ty=texture(rock_n,wp.xz*sc).xy*2.-1.,tz=texture(rock_n,wp.xy*sc).xy*2.-1.;
 vec3 lean=vec3(0.,-tx.y,tx.x)*w.x+vec3(ty.x,0.,-ty.y)*w.y+vec3(tz.x,-tz.y,0.)*w.z;
 vec2 ty2=texture(rock_n,wp.xz*sc*4.3).xy*2.-1.,tz2=texture(rock_n,mix(wp.zy,wp.xy,step(w.x,w.z)).yx*sc*4.3).yx*2.-1.;
 lean+=vec3(ty2.x,0.,-ty2.y)*w.y*.5+(w.x>w.z?vec3(0.,-tz2.y,tz2.x):vec3(tz2.x,-tz2.y,0.))*(1.-w.y)*.5; // finer grain, turned a quarter
 float lum=dot(a,vec3(.33));
 vec3 wn2=normalize(n+lean*1.5);
 NORMAL=normalize((VIEW_MATRIX*vec4(wn2,0.)).xyz);
 float broad=vn3(wp*.12);
 ALBEDO=a*mix(vec3(.24,.24,.255),vec3(.16,.155,.17),COLOR.r)*(.7+.6*broad);
 ALBEDO=mix(ALBEDO,vec3(.62,.68,.76),COLOR.b*smoothstep(.42,.75,wn2.y+(broad-.5)*.5+(lum-.3)*.6));
 float bed=strata>0.?smoothstep(.07,.0,abs(fract(wp.y*.085+.25*vn3(wp*.03))-.5))*strata:0.;
 ALBEDO=mix(ALBEDO,vec3(.34,.27,.2),bed*.85);
 ROUGHNESS=mix(.82,.42,smoothstep(.55,.75,broad))*(1.-COLOR.b*.1);
 SPECULAR=.45;
 float heat=COLOR.r*COLOR.r;
 vec3 e=hot*bed*.5*surge;
 if(COLOR.r>.01){
  // Metres to the seam, so it stays a seam where the field is flat.
  float field=vn3(wp*.04)-.5+.06*(vn3(wp*.3)-.5);
  float per_m=length(vec2(dFdx(field),dFdy(field)))/max(length(vec2(length(dFdx(wp)),length(dFdy(wp)))),1e-4);
  float c1=abs(field)*min(1.,.03/max(per_m,.004))*max(1.,.022/max(per_m,.004));
  // Only the hot rock is split: cold walls stay bare basalt.
  float gate=smoothstep(.74-.26*COLOR.r,.86-.14*COLOR.r,vn3(wp*.035+2.));
  // Lava seams: a white-hot core in a wide orange channel, a few to a wall.
  float crack=(1.6*smoothstep(.012,.0,c1)+.5*smoothstep(.04,.008,c1)+.12*smoothstep(.1,.02,c1))*gate;
  float pulse=.75+.25*sin(TIME*1.3+vn3(wp*.05)*12.);
  e+=hot*heat*crack*5.*pulse*surge;
 }
 // Light off the melt grazes the lower faces.
 float under=exp(-max(wp.y-lava_y,0.)/lava_h)*(.35+.65*clamp(.5-wn2.y*.8,0.,1.));
 float beside=COLOR.g*(.06+.30*max(-wn2.y*.5+.5,0.))+(.75+1.7*glare)*pow(COLOR.g,5.);
 float close=exp(-max(wp.y-lava_y,0.)/lava_h*3.6)*glare;
 EMISSION=e+hot*vec3(1.,.8,.6)*(beside*1.2*surge+under*.9)*lum+vec3(1.,.38,.08)*close*(.5+.5*clamp(.6-wn2.y*.6,0.,1.))*1.5*lum;
}
