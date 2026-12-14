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
 vec3 horizon=mix(vec3(.39,.17,.28),vec3(3.1,.92,.38),pow(a,4.));
 vec3 col=mix(horizon,vec3(.008,.028,.083),1.-exp(-y*10.));
 vec2 p=d.xz/(y+.035)*vec2(1.7,4.);
 float f=noise(p)*.56+noise(p*2.2)*.25+noise(p*5.3)*.13+noise(p*12.)*.06;
 // Two decks, with an underlit base and a displaced sun-facing cap.
 vec2 stars=d.xy/(.7+abs(d.z))*184.;
 vec2 cell=floor(stars);
 float star=(1.-smoothstep(.015,.22,length(fract(stars)-.5)))*smoothstep(.969,1.,hash(cell));
 star=mix(star,.0008,smoothstep(.26,.75,length(fwidth(stars))));
 col+=vec3(1.4,1.8,2.)*star*smoothstep(.04,.22,y);
 float moon=distance(d,normalize(vec3(.29,.206,-1.)));
 col+=vec3(.72,1.,1.38)*(.39*exp(-moon*11.)+(1.-smoothstep(.046,.048,moon))*(1.6+.45*noise(d.xy*149.)));
 col+=vec3(.35,.096,.18)*exp(-y*6.)*(.3+noise(d.xz*12.));
 vec2 q=p*.59+vec2(6.7,.29);
 float cap=.58*noise(q)+.28*noise(q*2.4)+.14*noise(q*6.1);
 float light=clamp(.44+2.7*(cap-noise(q+vec2(.07,.15))),0.,1.);
 col=mix(col,mix(vec3(.22,.12,.26),vec3(1.8,1.04,.74),light*a),smoothstep(.52,.8,cap)*smoothstep(.03,.17,y));
 vec3 base=mix(vec3(.13,.09,.24),vec3(1.49,.68,.44),a*a)+vec3(.32,.076,.18)*(1.-smoothstep(.46,.72,f));
 // Sample along the light direction to separate the shadowed core and silver edge.
 float ahead=noise(p+vec2(.21,.08))*.62+noise(p*2.2+vec2(.31,.12))*.38;
 float edge=smoothstep(.04,.31,f-ahead);
 base*=.57+.43*edge;
 base+=vec3(1.12,.49,.22)*edge*(.32+.84*a)+vec3(.095,.12,.24)*(1.-a);
 col=mix(col,base,smoothstep(.46,.74,f)*smoothstep(.02,.14,y)*.82);
 COLOR=mix(vec3(.064,.13,.31),vec3(1.),daybreak)*(col+vec3(1.,.57,.27)*(pow(a,28.)*.68+pow(a,480.)*3.+smoothstep(.99987,.99991,a)*5.));
}
