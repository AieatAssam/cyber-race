shader_type spatial;
// Basalt: foundry cavern, magma tube and vent. Triplanar scan darkened to black glassy
// rock, columnar jointing on walls, and cracks that glow with the heat behind them.
// COLOR.r = heat in the cracks, COLOR.g = lava light bouncing up from below, COLOR.b = ash/snow dusting.
uniform sampler2D rock_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform vec3 hot:source_color=vec3(1.,.3,.04);
uniform float surge=1.;
uniform float strata=0.;   // vent: bedding lines level in the world, so the climb reads as vertical
uniform bool shelf=false;
varying vec3 wp;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
 if(shelf) COLOR=vec4(.35,.67,0.,1.)*(1.-smoothstep(0.,15.,VERTEX.y)*.82);
}
float h31(vec3 p){return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453);}
float vn3(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(mix(h31(i),h31(i+vec3(1,0,0)),f.x),mix(h31(i+vec3(0,1,0)),h31(i+vec3(1,1,0)),f.x),f.y),
  mix(mix(h31(i+vec3(0,0,1)),h31(i+vec3(1,0,1)),f.x),mix(h31(i+vec3(0,1,1)),h31(i+vec3(1,1,1)),f.x),f.y),f.z);}
void fragment(){
 vec3 n=normalize(wn);
 vec3 w=pow(abs(n),vec3(4.)); w/=w.x+w.y+w.z;
 float sc=.09;
 vec3 a=texture(rock_a,wp.zy*sc).rgb*w.x+texture(rock_a,wp.xz*sc).rgb*w.y+texture(rock_a,wp.xy*sc).rgb*w.z;
 float lum=dot(a,vec3(.33));
 // Columnar joints: vertical prisms on the walls.
 vec2 cu=vec2(wp.x+wp.z*.7,wp.z-wp.x*.7)*.35;
 float col=abs(fract(cu.x+.5*floor(cu.y))-.5);
 float joint=smoothstep(.06,.0,col)*(1.-w.y);
 float h=lum+vn3(wp*.35)*.6-joint*.5;
 vec3 dpx=dFdx(VERTEX),dpy=dFdy(VERTEX);
 vec3 r1=cross(dpy,NORMAL),r2=cross(NORMAL,dpx);
 float det=dot(dpx,r1);
 vec3 gr=sign(det)*(dFdx(h)*r1+dFdy(h)*r2);
 NORMAL=normalize(abs(det)*NORMAL-2.2*gr);
 float glass=smoothstep(.55,.75,vn3(wp*.12));
 ALBEDO=mix(a*mix(vec3(.24,.25,.28),vec3(.16,.155,.17),COLOR.r)*(1.-joint*.6),vec3(.75,.8,.86),COLOR.b*smoothstep(.2,.7,n.y+vn3(wp*.5)*.5));
 float bed=smoothstep(.07,.0,abs(fract(wp.y*.085+.25*vn3(wp*.03))-.5))*strata;
 ALBEDO=mix(ALBEDO,vec3(.34,.27,.2),bed*.85);
 ROUGHNESS=mix(.75,.28,glass)*(1.-COLOR.b*.2);
 SPECULAR=.5;
 float c1=abs(vn3(wp*.04)-.5+.06*(vn3(wp*.3)-.5));
 // Only the hot rock is split: cold walls stay bare basalt.
 float gate=smoothstep(.74-.26*COLOR.r,.86-.14*COLOR.r,vn3(wp*.035+2.));
 // Lava seams: a white-hot core in a wide orange channel, a few to a wall.
 float crack=(1.6*smoothstep(.012,.0,c1)+.5*smoothstep(.04,.008,c1)+.12*smoothstep(.1,.02,c1))*gate;
 float pulse=.75+.25*sin(TIME*1.3+vn3(wp*.05)*12.);
 float heat=COLOR.r*COLOR.r;
 EMISSION=hot*bed*.5*surge+hot*heat*crack*7.*pulse*surge+hot*vec3(1.,.7,.5)*COLOR.g*(.05+.25*max(-n.y*.5+.5,0.))*lum*1.2*surge;
}
