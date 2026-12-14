shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;

void fragment(){
 float x=abs(UV.x),s=UV.y;
 float n=texture(grain,UV*.006).r;
 float pool=smoothstep(.43,.61,n*.64+.36*texture(grain,UV*.021).r);
 float fine=texture(grain,UV*vec2(1.15,.81)).r-.5;
 float aggregate=texture(grain,UV*.48).r-.5;
 pool*=1.-.22*smoothstep(4300.,4800.,s);
 float line=(1.-smoothstep(.058,.1,abs(x-3.45)))*step(5.,mod(s,12.));
 line=max(line,1.-smoothstep(.08,.14,abs(x-10.)));
 vec3 tar=vec3(.053,.064,.092)*(1.-.56*pool+.72*fine+.48*aggregate);
 float coarse=texture(grain,UV*.24).r;
 float wear=smoothstep(.17,.43,coarse+fine*.52);
 tar=mix(tar,vec3(.53,.58,.64),line*wear);
 tar=mix(tar,mix(vec3(.04,.055,.085),vec3(.95,.37,.03),step(.5,fract((s+x)*.25))),step(10.35,x));
 float joint=1.-smoothstep(.016,.055,abs(mod(s+12.,24.)-12.));
 float drain=step(9.44,x)*step(x,9.82)*step(mod(s,16.),1.6);
 float slots=step(.37,fract(s*9.))*step(9.51,x)*step(x,9.75);
 float rut=1.-smoothstep(.21,.63,abs(mod(x+1.68,3.45)-1.68)-.87);
 tar*=1.-.105*rut-.76*joint;
 ALBEDO=mix(tar,vec3(.14-.136*slots),drain);
 ROUGHNESS=.42-.37*pool+.075*line+.09*fine;
 METALLIC=.34;
 NORMAL_MAP=vec3(.5+(.16*fine+.023*(coarse-.5))*(1.-pool),.5+(n-.5)*.021+.063*aggregate*(1.-pool)+joint*.13+drain*slots*.2,1.);
 float starts[20]=float[20](410.,980.,1560.,2350.,2950.,3950.,4650.,5340.,6010.,6650.,7350.,8090.,8530.,9540.,10100.,10610.,11100.,11710.,12200.,12720.);
 float pad=0.;
 for(int i=0;i<20;i++){pad+=step(starts[i],s)*step(s,starts[i]+34.);}
 EMISSION=vec3(.07,2.,1.)*pad*step(x,2.3)*(.18+step(.68,fract((s+x*.75)*.31))+step(2.1,x));
 EMISSION+=mix(vec3(.01,.22,.4),vec3(.51,.03,.19),step(UV.x,0.))*pool*pow(x/11.5,3.)*(.45+.55*sin(s*.32));
}
