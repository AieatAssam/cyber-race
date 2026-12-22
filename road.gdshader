shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap_anisotropic;

uniform vec3 guide_light = vec3(.06,.48,.78);
uniform float line_hint;
// Car distance, boost intensity, induction pulse, Flux route.
uniform vec4 induction;
uniform float weather;
uniform float storm_coast=0.;
uniform float alpine=0.;
uniform float detail=1.;
uniform float planar;
uniform sampler2D reflected : filter_linear;
uniform sampler2D micro:repeat_enable,filter_linear_mipmap_anisotropic;
uniform float relief=1.;
#include "res://coverage.gdshaderinc"
vec2 hash2(vec2 p){
 vec3 p3=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
 p3+=dot(p3,p3.yzx+33.33);
 float a=fract((p3.x+p3.y)*p3.z)*6.2831853;
 return vec2(cos(a),sin(a));
}
vec3 hash3(vec2 p){
 vec3 p3=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
 p3+=dot(p3,p3.yxz+33.33);
 return fract((p3.xxy+p3.yzz)*p3.zyx);
}
float perlin(vec2 p){
 vec2 i=floor(p),f=fract(p);
 vec2 u=f*f*f*(f*(f*6.-15.)+10.);
 float a=dot(hash2(i),f);
 float b=dot(hash2(i+vec2(1.,0.)),f-vec2(1.,0.));
 float c=dot(hash2(i+vec2(0.,1.)),f-vec2(0.,1.));
 float d=dot(hash2(i+vec2(1.,1.)),f-vec2(1.,1.));
 return mix(mix(a,b,u.x),mix(c,d,u.x),u.y)*.82+.5;
}
float puddle_fbm(vec2 p){
 mat2 rot=mat2(vec2(.8,.6),vec2(-.6,.8));
 float v=0.;
 v+=.56*perlin(p);
 p=rot*p*2.03+vec2(17.3,31.7);
 v+=.28*perlin(p);
 p=rot*p*2.05+vec2(43.1,11.9);
 v+=.16*perlin(p);
 return v;
}
vec3 rain_ring(vec2 p,float t,float footprint){
 vec2 cid=floor(p),cuv=fract(p);
 vec3 h=hash3(cid);
 float phase=t+h.z*7.13;
 float age=fract(phase);
 float cycle=floor(phase);
 vec2 drop=mix(vec2(.18),vec2(.82),hash3(cid+cycle*vec2(17.3,31.7)).xy);
 vec2 center=cuv-drop;
 float radius=length(center);
 vec2 dir=center/max(radius,.001);
 float wave=radius-.175*age;
 float env=age*(1.-age)*(1.-smoothstep(.14,.18,radius));
 float aa=1.-smoothstep(.03,.16,footprint);
 float amp=sin(wave*135.)*exp(-abs(wave)*42.)*env*aa;
 return vec3(dir,amp);
}
void fragment(){
 float x=abs(UV.x),s=UV.y;
 vec4 micro_map=vec4(.5,.5,.5,1.);
 float focus=1.-smoothstep(8.,44.,length(VERTEX));
 // focus is exactly 0 past 44 m, where the mix returns micro_map unchanged: skip the fetch there.
 if(detail>.5&&focus>0.) micro_map=mix(micro_map,texture(micro,UV*.67,1.75),focus);
 vec2 slide=vec2(dot(VIEW,TANGENT),dot(VIEW,BINORMAL))*detail*.023*(micro_map.b-.5);
 float n=texture(grain,UV*.006).r;
 float rut=1.-smoothstep(.16,.52,abs(abs(mod(x+1.72,3.45)-1.72)-.87));
 // Water lies in long runs down the road. Round pools flick past at 160 m/s and the reflections strobe.
 vec2 ground=UV*vec2(.40,.034);
 float wetness=(weather>.5 && weather<1.5)?0.:(weather>1.5?1.:1.-smoothstep(4200.,4750.,s));
 // Water drains away at the tunnel mouth. The sealed tube stays dry.
 if(storm_coast>.5 && weather<.5) wetness=1.-smoothstep(3270.,3450.,s);
 float basin=0.;
 if(wetness>0.) basin=max(0.,puddle_fbm(ground)+.105*rut+.075*x/10.-.065)*wetness;
 float fw=clamp(fwidth(basin)*1.6,.025,.14);
 float damp=smoothstep(.14,.50,basin);
 float film=smoothstep(.42-fw,.60+fw,basin);
 float pool=smoothstep(.52-fw,.68+fw,basin);
 float fine=texture(grain,(UV+slide)*vec2(1.15,.81),1.35).r-.5;
 float aggregate=texture(grain,UV*.48,1.85).r-.5;
 fine*=detail*(.16+.5*focus);
 float sheen=texture(grain,UV*vec2(.36,.018),.8).r;
 mat2 rrot=mat2(vec2(.8,.6),vec2(-.6,.8));
 mat2 rrot_inv=mat2(vec2(.8,-.6),vec2(.6,.8));
 vec2 ripple_vec=vec2(0.);
 vec2 uv1=UV*1.6,uv2=rrot*(UV*2.45)+vec2(11.3,5.7);
 float fw1=length(fwidth(uv1)),fw2=length(fwidth(uv2));
 if(pool*focus>0.){
  vec3 r1=rain_ring(uv1,TIME*1.45,fw1);
  vec3 r2=rain_ring(uv2,TIME*1.92,fw2);
  ripple_vec=(r1.xy*r1.z+(rrot_inv*r2.xy)*r2.z)*pool*focus;
 }
 float oil=smoothstep(.68,.77,texture(grain,UV*.062).r);
 float skid=edge_aa(abs(abs(UV.x-2.*sin(s*.05))-.85),.105)*smoothstep(.45,.63,n);
 float line=(edge_aa(3.37,x)-edge_aa(3.53,x))*band(-s/12.,7./12.);
 line=max(line,edge_aa(9.89,x)-edge_aa(10.11,x));
 vec3 tar=vec3(.053,.064,.092)*max(.18,1.-.34*damp-.14*film-.24*pool+(.61*fine+.62*aggregate)*(1.-pool));
 float coarse=texture(grain,UV*.24).r;
 float wear=smoothstep(.17,.43,coarse+fine*.52);
 tar=mix(tar,vec3(.69,.74,.78),line*wear);
 tar=mix(tar,mix(vec3(.04,.055,.085),vec3(.95,.37,.03),band(-(s+x)*.25,.5)),edge_aa(10.35,x));
 float joint=band((s+.035)/24.,.07/24.);
 float drain=edge_aa(9.44,x)*edge_aa(x,9.82)*band(s/16.,.1);
 float slots=band(-s*9.,.63)*edge_aa(9.51,x)*edge_aa(x,9.75);

 vec2 patch_uv=abs(mod(UV+vec2(4.6,2.),vec2(15.,41.))-vec2(7.5,20.5));
 float repair=edge_aa(patch_uv.x,1.43+.068*coarse)*edge_aa(patch_uv.y,2.73+.076*coarse);
 float fracture=edge_aa(abs(mod(s+.43*x+1.3*n+.18*coarse,18.7)-7.),.024)*smoothstep(.36,.6,n);
 tar*=1.-(.19*repair+.58*fracture)*(1.-line)*focus;
 tar*=(1.-.105*rut-.47*joint)*(1.-.52*skid-.24*oil);
 AO=mix(micro_map.a,1.,pool)*clamp(1.-joint*.58-drain*slots*.35-abs(aggregate)*.23*(1.-pool),.2,1.);
 // Oil only shows its colour where the surface is wet; on dry asphalt it is just a darker stain.
 tar+=oil*damp*vec3(.021,.006,.038);
 ALBEDO=mix(tar,vec3(.14-.136*slots),drain);
 float base_rough=.78-.36*damp-.074*rut-.035*oil+.075*line+(.017*fine+.06*(sheen-.5))*(1.-film);
 base_rough=mix(base_rough,.16,film);
 base_rough=mix(base_rough,.06,pool);
 METALLIC=.055+.08*film+.16*pool;
 SPECULAR=.19+.12*film+.19*pool;
 // Smooth tyre-polished sealant broken by rough patches and painted markings.
 float seal=detail*(1.-film)*(1.-line)*(1.-drain)*(.32+.68*rut)*smoothstep(.2,.66,sheen);
 base_rough-=.19*seal;
 SPECULAR+=.14*seal;
 if(alpine>.5 && detail>.5){
  float cold=1.-smoothstep(4930.,5180.,s)+smoothstep(10950.,11250.,s);
  // Glaze lies in sheets many car lengths long, worn off along the wheel lines; dry snow snakes across it.
  float lay=texture(grain,UV*vec2(.0125,.0017)).r*.62+texture(grain,UV*vec2(.031,.0024)+.4).r*.38;
  float ice=cold*(1.-line)*smoothstep(.36,.64,lay+.05*smoothstep(6.,10.,x)-.07*rut);
  float dust=cold*(1.-line)*smoothstep(.56,.80,texture(grain,vec2(UV.x+.08*s,s)*vec2(.021,.0016)+.7).r+.10*fine+.14*smoothstep(5.,10.,x)-.16*rut);
  // Seen along the road the sheets shorten into spots, so far off they settle to their average.
  float along=smoothstep(9.,48.,length(VERTEX));
  ice=mix(ice,.42*cold*(1.-line)*(1.-.35*rut),along);
  dust=mix(dust,.16*cold*(1.-line)*(1.-.5*rut),along);
  ALBEDO=mix(ALBEDO,vec3(.12,.17,.22),ice*.30);
  // Black ice: glossy enough to carry the aurora, the lamps and tail lights.
  base_rough=mix(base_rough,.15+.05*(1.-lay)+.02*fine,ice);
  SPECULAR=mix(SPECULAR,.55,ice);
  ALBEDO=mix(ALBEDO,vec3(.40,.46,.52),dust*.55);
  base_rough=mix(base_rough,.86,dust*.8);
 }
 float micro_atten=(1.-.75*film)*(1.-pool);
 NORMAL_MAP=vec3(.5+(.017*fine+.012*(coarse-.5))*micro_atten,.5+((n-.5)*.021+.009*aggregate+joint*.044)*micro_atten+drain*slots*.2,1.);
 NORMAL_MAP.xy+=ripple_vec*.26;
 NORMAL_MAP.xy+=(micro_map.xy-.5)*.022*micro_atten;
 float dist_floor=mix(.085,.055,pool)+.185*smoothstep(16.,110.,length(VERTEX))*(1.-.65*pool);
 ROUGHNESS=slope_roughness(NORMAL_MAP.xy,max(base_rough+.035*(micro_map.b-.5)*micro_atten,dist_floor));
 EMISSION=vec3(0.);
 EMISSION+=vec3(.08,1.45,.8)*line_hint*band((s+x-2.58)/6.,.14)*edge_aa(x,.65);
 float beam=exp(-abs(x-1.12)*.52)*focus;
 EMISSION+=vec3(.59,.71,.89)*wear*line*beam;
 // Micro-LED futuristic lane traces
 float lane_trace=(edge_aa(3.41,x)-edge_aa(3.49,x))*band(-s*.22,.35);
 EMISSION+=guide_light*lane_trace*(.38+.45*focus);
 // Recessed light strips. The outer circuit lights in sequence ahead
 // of the car, then fades to its low-power state between boosts.
 float ahead=s-induction.x;
 float chase=1.-smoothstep(8.,96.,abs(ahead-12.));
 float surge=chase*max(induction.y,induction.z);
 float rail=edge_aa(8.25,x)-edge_aa(8.42,x);
 float fin=(edge_aa(7.32,x)-edge_aa(8.19,x))*band((s+x*1.35)/5.,.175);
 float cell=band(s/20.,.88);
 vec3 wiring=mix(guide_light,mix(vec3(1.,.13,.53),vec3(1.,.55,.06),step(0.,UV.x)),induction.w);
 float spill=max(0.,1.-abs(x-8.34)*.58);
 EMISSION+=wiring*(cell*(rail*(.62+surge*2.5)+fin*(.17+surge*1.1))
                    +spill*spill*(.033+.12*film+surge*.32));
 // Paired inset reflectors pick out the outer edges through dark bends.
 float stud=edge_aa(9.12,x)*edge_aa(x,9.38);
 float pair=band(s/24.,.048)+band((s-2.)/24.,.025);
 EMISSION+=guide_light*stud*pair*(1.6+.8*film);
 // Electroadhesion wall (7500..8450m): pulsing magnetic clamp rails & flux chevrons
 float wall_zone=edge_aa(7490.,s)*edge_aa(s,8460.);
 if(wall_zone>.01){
  float mag_rail=edge_aa(8.65,x)*edge_aa(x,9.10)+edge_aa(2.35,x)*edge_aa(x,2.75);
  float flux_chev=band(-(s-abs(x)*1.1+TIME*24.)*.18,.06)*edge_aa(3.1,x)*edge_aa(x,8.4);
  vec3 mag_col=mix(vec3(.08,.78,1.35),vec3(.55,.24,1.35),.5+.5*sin(s*.08-TIME*6.));
  EMISSION+=mag_col*wall_zone*(mag_rail*.85+flux_chev*.4);
 }
 if(planar>.0){
  vec2 offset=ripple_vec*.05+vec2(aggregate,sheen-.5)*.002*(1.-pool);
  vec3 mirror=texture(reflected,clamp(vec2(1.-SCREEN_UV.x,SCREEN_UV.y)+offset,vec2(.001),vec2(.999))).rgb;
  float fresnel=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
  float sheen_ramp=mix(.012*damp+.08*film,.31+.48*fresnel,pool);
  EMISSION+=mirror*sheen_ramp*planar;
 }
 EMISSION+=mix(vec3(.01,.22,.4),vec3(.51,.03,.19),edge_aa(UV.x,0.))*pool*.24*pow(x/11.5,3.)*(.45+.55*sin(s*.32));
}
