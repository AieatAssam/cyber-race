shader_type spatial;
// Seabed under the tube, detail from scanned ground. COLOR.r trench (black basalt), COLOR.g
// reef (pale coral sand), COLOR.b drowned city silt. Caustics fade with depth.
uniform float caustic=1.;
uniform sampler2D cau:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D mud:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D mud_n:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D rock:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
varying vec3 wp;
varying vec3 vc;
void vertex(){
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;vc=COLOR.rgb;
 TANGENT=vec3(1.,0.,0.); BINORMAL=vec3(0.,0.,1.);
}
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
void fragment(){
 vec2 p=wp.xz, q=mat2(vec2(.81,.59),vec2(-.59,.81))*p;
 float big=vn(p*.045)*.6+vn(p*.16)*.4;
 // Two sizes of the same scan, turned against each other, so the tile never shows.
 vec3 m=texture(mud,p/3.7).rgb*texture(mud,q/17.).rgb*3.2;
 vec3 r=texture(rock,p/6.5).rgb*texture(rock,q/29.).rgb*3.2;
 float bare=clamp(vc.r*1.3+smoothstep(.55,.75,big+.25*texture(rock,q/11.).r-.1)*(.35+.4*vc.g),0.,1.);
 float lm=dot(m,vec3(.33)),lr=dot(r,vec3(.33));
 vec3 sand=mix(vec3(.5,.47,.38),vec3(.6,.55,.47),vc.g);
 sand=mix(sand,vec3(.36,.36,.29),vc.b);
 vec3 stone=mix(vec3(.3,.29,.26),vec3(.06,.06,.07),vc.r);
 ALBEDO=mix(sand*(.35+1.5*lm),stone*(.4+1.9*lr),bare)*(.7+.5*big);
 ROUGHNESS=.95;
 SPECULAR=.25;
 // Current ripples in the sand, gone before they get finer than a pixel.
 float ph=p.x*4.6+p.y*1.9+vn(p*.23)*9.;
 float rip=cos(ph)*(1.-smoothstep(.6,2.2,fwidth(ph)))*(1.-bare)*smoothstep(.25,.6,vn(p*.09+7.));
 vec3 n=mix(texture(mud_n,p/3.7).rgb,texture(rock_n,p/6.5).rgb,bare);
 NORMAL_MAP=vec3(clamp(n.xy+vec2(.924,.382)*rip*.09,0.,1.),n.z);
 NORMAL_MAP_DEPTH=1.1;
 ALBEDO*=1.+.16*rip;
 float depth=clamp(-wp.y/70.,0.,1.);
 float k=pow(texture(cau,p/61.).g,1.6);
 EMISSION=vec3(.3,.8,.72)*ALBEDO*k*caustic*(1.-depth)*(1.-vc.r)*4.;
}
