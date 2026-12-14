shader_type sky;
uniform float daybreak;
uniform vec3 sun = vec3(-0.36,0.15,-0.92);
float hash(vec2 p){ vec3 q=fract(p.xyx*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
float noise(vec2 p){vec2 i=floor(p),u=fract(p);u=u*u*(3.-2.*u);return mix(mix(hash(i),hash(i+vec2(1,0)),u.x),mix(hash(i+vec2(0,1)),hash(i+1.),u.x),u.y);}
#include "res://coverage.gdshaderinc"
void sky(){
 vec3 d=EYEDIR;
 float y=max(d.y,0.);
 float a=max(dot(d,normalize(sun)),0.);
 vec3 horizon=mix(vec3(.58,.15,.24),vec3(3.1,.92,.38),pow(a,4.));
 vec3 col=mix(horizon,vec3(.009,.018,.094),1.-exp(-y*10.));
 vec2 p=d.xz/(y+.035)*vec2(1.7,4.);
 float f=noise(p)*.56+noise(p*2.2)*.25+noise(p*5.3)*.13+noise(p*12.)*.06;
 col=mix(col,mix(vec3(.09,.075,.23),vec3(1.65,1.15,.91),a*a),smoothstep(.49,.78,f)*smoothstep(.015,.15,y)*.75);
 float arc=abs(d.y-.30-.25*d.x+.07*d.z);
 col=mix(col,vec3(.09,.095,.16),1.-smoothstep(.041,.043,arc));
 col+=vec3(.84,.49,.22)*(1.-smoothstep(.001,.003,abs(arc-.037)));
 col+=vec3(1.,2.,3.)*band(-atan(d.x,d.z)*24.-TIME*.35,.09)*(1.-smoothstep(.001,.003,arc));
 col+=edge_aa(arc,.04)*(.18*band(-atan(d.x,d.z)*142.,.52)+vec3(.55,.32,.14)*band(-arc*156.,.09));
 COLOR=mix(vec3(.064,.13,.31),vec3(1.),daybreak)*(col+vec3(1.,.57,.27)*(pow(a,28.)*.9+pow(a,480.)*3.+smoothstep(.99987,.99991,a)*18.));
}
