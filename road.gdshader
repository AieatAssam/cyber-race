shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap_anisotropic;

uniform float line_hint;
uniform float weather;
uniform float detail=1.;
uniform float planar;
uniform sampler2D reflected : filter_linear;
uniform sampler2D micro:repeat_enable,filter_linear_mipmap_anisotropic;
uniform float relief=1.;
#include "res://coverage.gdshaderinc"
void fragment(){
 float x=abs(UV.x),s=UV.y;
 vec4 micro_map=vec4(.5,.5,.5,1.);
 float focus=1.-smoothstep(6.,36.,length(VERTEX));
 if(detail>.5) micro_map=mix(micro_map,texture(micro,UV*.67,1.75),focus);
 vec2 slide=vec2(dot(VIEW,TANGENT),dot(VIEW,BINORMAL))*detail*.023*(micro_map.b-.5);
 float n=texture(grain,UV*.006).r;
 float pool=smoothstep(.43,.61,n*.64+.36*texture(grain,UV*.021).r);
 float fine=texture(grain,(UV+slide)*vec2(1.15,.81),1.35).r-.5;
 float aggregate=texture(grain,UV*.48,1.85).r-.5;
 pool*=weather==1.?0.:(weather==2.?1.:1.-.88*smoothstep(4300.,4800.,s));
 fine*=detail*(.16+.5*focus);
 float sheen=texture(grain,UV*vec2(.36,.018),.8).r;
 pool=smoothstep(.08,.92,pool+.28*(sheen-.5));
 float oil=smoothstep(.68,.77,texture(grain,UV*.062).r);
 float skid=edge_aa(abs(abs(UV.x-2.*sin(s*.05))-.85),.105)*smoothstep(.45,.63,n);
 float line=(edge_aa(3.37,x)-edge_aa(3.53,x))*band(-s/12.,7./12.);
 line=max(line,edge_aa(9.89,x)-edge_aa(10.11,x));
 vec3 tar=vec3(.053,.064,.092)*(1.-.56*pool+.5*fine+.36*aggregate);
 float coarse=texture(grain,UV*.24).r;
 float wear=smoothstep(.17,.43,coarse+fine*.52);
 tar=mix(tar,vec3(.69,.74,.78),line*wear);
 tar=mix(tar,mix(vec3(.04,.055,.085),vec3(.95,.37,.03),band(-(s+x)*.25,.5)),edge_aa(10.35,x));
 float joint=band((s+.035)/24.,.07/24.);
 float drain=edge_aa(9.44,x)*edge_aa(x,9.82)*band(s/16.,.1);
 float slots=band(-s*9.,.63)*edge_aa(9.51,x)*edge_aa(x,9.75);
 float rut=1.-smoothstep(.21,.63,abs(mod(x+1.68,3.45)-1.68)-.87);
 tar*=(1.-.105*rut-.47*joint)*(1.-.52*skid-.24*oil);
 AO=micro_map.a*clamp(1.-joint*.58-drain*slots*.35-abs(aggregate)*.23,.2,1.);
 tar+=oil*vec3(.021,.006,.038);
 ALBEDO=mix(tar,vec3(.14-.136*slots),drain);
 ROUGHNESS=.445-.045*oil-.39*pool+.075*line+.017*fine+.06*(sheen-.5);
 METALLIC=.34;
 NORMAL_MAP=vec3(.5+(.017*fine+.012*(coarse-.5))*(1.-pool),.5+(n-.5)*.021+.009*aggregate*(1.-pool)+joint*.044+drain*slots*.2,1.);
 NORMAL_MAP.xy+=(micro_map.xy-.5)*.022*(1.-pool);
 ROUGHNESS=slope_roughness(NORMAL_MAP.xy,max(ROUGHNESS+.035*(micro_map.b-.5),.155+.185*smoothstep(12.,95.,length(VERTEX))));
 float starts[20]=float[20](410.,980.,1560.,2350.,2950.,3950.,4650.,5340.,6010.,6650.,7350.,8090.,8530.,9540.,10100.,10610.,11100.,11710.,12200.,12720.);
 float pad=0.;
 for(int i=0;i<20;i++){pad+=edge_aa(starts[i],s)*edge_aa(s,starts[i]+34.);}
 EMISSION=vec3(.07,1.56,.87)*pad*edge_aa(x,2.3)*(.18+band(-(s+x*.75)*.31,.32)+edge_aa(2.1,x));
 EMISSION+=vec3(.08,1.45,.8)*line_hint*band((s+x-2.58)/6.,.14)*edge_aa(x,.65);
 if(planar>.0) EMISSION+=texture(reflected,vec2(1.-SCREEN_UV.x,SCREEN_UV.y)+slide*.07).rgb*pool*.37*planar;
 EMISSION+=mix(vec3(.01,.22,.4),vec3(.51,.03,.19),edge_aa(UV.x,0.))*pool*pow(x/11.5,3.)*(.45+.55*sin(s*.32));
}
