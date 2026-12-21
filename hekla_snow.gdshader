shader_type spatial;
// Tundra and summit ground. COLOR.r = black basalt, COLOR.g = blue glacier ice (crevasse
// walls), COLOR.b = lava heat (crater floor). Wind-packed snow from the scan at two scales,
// sastrugi streaks, glints, and a moving aurora sheen on up-facing snow.
uniform sampler2D snow_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D snow_n:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D rock_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform vec3 aurora:source_color=vec3(.1,.9,.5);
uniform float sheen=1.;
varying vec3 wp;
varying vec3 wn;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;wn=NORMAL;}
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
void fragment(){
 vec3 n=normalize(wn);
 float steep=smoothstep(.3,.62,1.-n.y);
 float dist=length(VERTEX);
 float far=smoothstep(20.,140.,dist);
 vec2 uv=wp.xz*.19; vec2 uv2=mat2(vec2(.8,.6),vec2(-.6,.8))*wp.xz*.027;
 // Walls project sideways so the scan does not smear down them.
 vec2 wuv=vec2(wp.x+wp.z,wp.y)*.11;
 vec3 sn=mix(texture(snow_a,uv).rgb,texture(snow_a,uv2).rgb,far);
 vec3 rk=mix(texture(rock_a,uv*.6).rgb,texture(rock_a,wuv).rgb,steep)*vec3(.32,.33,.36);
 float drift=vn(wp.xz*vec2(.05,.4)+7.)*.6+vn(wp.xz*.9)*.4;
 float rockw=clamp(COLOR.r*1.6+steep*(.35+COLOR.r)-(1.-COLOR.r)*.25+(drift-.5)*.7*COLOR.r,0.,1.);
 rockw=smoothstep(.35,.65,rockw);
 float ice=COLOR.g*smoothstep(.15,.5,1.-n.y+COLOR.g*.3);
 // Two turned noise scales and warped strata. Axis-aligned cells crossed with flat layers
 // tiled the crevasse walls like brickwork.
 float iv=vn(mat2(vec2(.8,.6),vec2(-.6,.8))*wuv*1.3)*.6+vn(mat2(vec2(.6,-.8),vec2(.8,.6))*wuv*3.1+4.)*.4;
 vec3 icec=mix(vec3(.05,.24,.4),vec3(.3,.62,.78),iv)*(.72+.28*sin(wp.y*.9+iv*3.5+(wp.x+wp.z)*.04));
 vec3 col=mix(sn*vec3(.86,.93,1.)*(.8+.3*drift),rk,rockw);
 col=mix(col,icec,ice)*mix(.08,1.,COLOR.a);
 ALBEDO=col;
 vec2 nx=mix(texture(snow_n,uv).xy,texture(rock_n,mix(uv*.6,wuv,steep)).xy,rockw)*2.-1.;
 NORMAL_MAP=vec3(nx*.5+.5,1.);
 NORMAL_MAP_DEPTH=mix(.9,1.6,rockw);
 ROUGHNESS=mix(mix(.62,.85,rockw),.34,ice);
 SPECULAR=mix(.35,.55,ice);
 // Glints: sparse crystal faces that catch the light as the view moves.
 float g=step(.985,h21(floor(wp.xz*26.)+floor(VIEW.xy*7.)))*(1.-rockw)*(1.-far);
 float sh=(.5+.5*vn(wp.xz*.012+vec2(TIME*.05,0.)))*max(n.y,0.)*(1.-rockw);
 EMISSION=aurora*sheen*(sh*.035*sn.g+g*.25)+icec*ice*.3*sheen*COLOR.a+vec3(1.,.28,.04)*COLOR.b*COLOR.b*(1.5+vn(wp.xz*.3+TIME*.2));
}
