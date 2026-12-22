shader_type spatial;
render_mode cull_disabled;
// Lava under its own skin: great dark rafts of every size (hekla_crust.png, tools/hekla_surfaces.py), most seams
// healed or a dull hairline, a few torn wide where the melt wells up. Emission follows a black-body ramp.
// world=true: a lake, mapped in world metres. Otherwise UV = metres across / along and the skin runs down +V.
uniform bool world=false;
uniform float speed=3.;  // metres a second
uniform float tile=170.; // metres one repeat of the skin covers
uniform float heat=0.;   // 0 a quiet lake .. 1 a river torn open
uniform sampler2D crust_map:repeat_enable,filter_linear_mipmap_anisotropic; // R plate edges, G hairlines, B relief, A tone
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
// Black-body colours: dull red skin, orange melt, yellow only where it is freshly torn open.
vec3 ramp(float t){return vec3(5.5*pow(t,1.6),3.6*pow(t,3.8),1.1*pow(t,8.));}
void fragment(){
 float t=TIME;
 vec2 p; float pour=0.,shore=0.;
 if(world){
  p=wp.xz+vec2(t*speed,sin(t*.031)*4.);
  pour=1.-COLOR.g;  // under a fall the lake is open melt
  shore=1.-COLOR.r; // and at the bank the skin breaks up and churns
 }else p=vec2(UV.x,UV.y-t*speed)*vec2(1.,.55);
 float px=length(fwidth(p));
 vec4 c=texture(crust_map,p/tile);
 vec4 near=texture(crust_map,p/tile*5.3+.37); // the same skin again at arm's length, for relief only
 float edge=c.r*c.r*.04*tile,hair=c.g*c.g*.02*tile; // metres
 // Upwelling opens the seams over it; between upwellings they chill shut.
 float up=vn(p*.021+vec2(t*.012,3.))*.68+vn(p*.067-vec2(0.,t*.02))*.32;
 up+=.34*heat+.5*pour+.30*shore*(.3+1.2*vn(p*.12+vec2(0.,t*.35)));
 float wide=.12+tile*.034*pow(smoothstep(.56,.94,up),1.7);
 float tear=1.-smoothstep(wide*.6,wide+px,edge);
 float skin=smoothstep(.3,.72,vn(p*vec2(.9,.34)+c.b*2.+t*.05)*.55+near.b*.6); // thin dark film dragged over the melt
 float seam=exp(-max(edge-wide,0.)/(.2+.22*wide));
 float open=tear*(.40+.30*smoothstep(.5,.85,up)-.17*skin);
 float glow=seam*(.13+.30*smoothstep(.42,.72,up));
 float thin=(1.-smoothstep(.02,.13+px,hair))*min(1.,.16/(.05+px))*smoothstep(.36,.62,up)*.33;
 float churn=max(pour,shore*shore)*smoothstep(.42,.72,vn(p*.34+vec2(t*.5,0.))*.6+vn(p*1.1-vec2(0.,t*.9))*.4)*.66;
 float temp=clamp(max(max(open,glow),max(thin,churn)),0.,.85);
 float crust=(1.-tear)*(1.-smoothstep(.2,.45,temp));
 float rel=c.b*1.6+near.b*.7;
 ALBEDO=vec3(.046,.041,.041)*(.35+.9*c.a)*(.25+.55*rel)*crust;
 ROUGHNESS=mix(.42,.66+.3*(1.-c.a),crust); // fresh skin is glassy
 vec3 dpx=dFdx(VERTEX),dpy=dFdy(VERTEX);
 vec3 r1=cross(dpy,NORMAL),r2=cross(NORMAL,dpx);
 float det=dot(dpx,r1);
 float hh=rel*.55*crust-tear*.6;
 NORMAL=normalize(abs(det)*NORMAL-sign(det)*(dFdx(hh)*r1+dFdy(hh)*r2)/(1.+px*2.));
 EMISSION=ramp(temp)*(.92+.08*sin(t*1.7+up*30.));
}
