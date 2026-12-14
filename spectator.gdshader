shader_type spatial;
uniform int fabric;
varying vec3 coat;
varying vec3 local;
void vertex(){
 float phase=INSTANCE_CUSTOM.a;
 local=VERTEX;
 float h=VERTEX.y;
 if(phase<0.){
  float travel=fract(TIME*.066-phase);
  float stride=sin(TIME*6.22-phase*8.)*sign(VERTEX.x);
  VERTEX.z+=stride*(max(.88-h,0.)*.31-.13*smoothstep(.18,.23,abs(VERTEX.x)));
  VERTEX.y+=.024*stride*stride+max(0.,.42-h)*.21*max(0.,cos(TIME*6.22-phase*8.)*sign(VERTEX.x));
  VERTEX.xz*=travel<.5?1.:-1.;
  VERTEX.z+=10.-40.*abs(travel-.5);
 }else{
  VERTEX.x+=h*.024*sin(TIME*2.9+phase);
  VERTEX.y+=smoothstep(.8,1.93,h)*.054*sin(phase+TIME*5.1);
 }
 coat=INSTANCE_CUSTOM.rgb;
}
void fragment(){
 vec3 skin=mix(vec3(.22,.082,.048),vec3(.81,.48,.31),coat.b);
 ALBEDO=fabric==0?coat:(fabric==1?skin:(fabric==2?vec3(.024,.038,.081):(fabric==3?vec3(.026,.018,.024):coat.brg)));
 if(fabric==0 || fabric==2){
  float fold=local.y*65.+4.*sin(local.x*13.+local.y*8.)+local.z*18.;
  float fade=1.-smoothstep(.012,.06,length(fwidth(local)));
  ALBEDO*=1.+.13*sin(fold)*fade;
  NORMAL=normalize(NORMAL+vec3(.045,.11,0.)*cos(fold)*fade);
  if(fabric==0 && local.z>.08 && abs(local.x)<.009) ALBEDO*=.24;
 }
 ROUGHNESS=fabric==4?.29:(fabric==3?.41:.76);
 float rim=pow(1.-max(0.,dot(NORMAL,VIEW)),3.);
 EMISSION=ALBEDO*.24+mix(vec3(.026,.27,.44),vec3(.56,.042,.19),smoothstep(-.3,.3,NORMAL.x))*rim;
}
