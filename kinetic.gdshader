shader_type spatial;
render_mode unshaded,cull_disabled;
uniform int kind;
uniform float launch_phase;
varying vec3 light;
void vertex(){
 vec4 seed=INSTANCE_CUSTOM;
 float d=distance(MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD);
 light=seed.rgb;
 if(kind!=2){
  vec3 size=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
  vec3 expand=max(vec3(1.),min(.83,2.5*d/(VIEWPORT_SIZE.y*PROJECTION_MATRIX[1][1]))/max(size,vec3(.001)));
  VERTEX*=expand;
  light/=max(expand.x,max(expand.y,expand.z));
 }
 if(kind==0){
  VERTEX.x+=mod(TIME*2.2+seed.a,26.)-13.;
 }else if(kind==1){
  float phase=MODEL_MATRIX[3].z*.11+seed.a*.64;
  VERTEX.x+=sin(phase+d*.13)*(1.-smoothstep(0.,160.,d))*2.;
  light=mix(vec3(.006,.019,.081),mix(vec3(.02,1.41,3.),vec3(2.2,.027,.57),.5+.5*sin(phase*.31)),pow(.5+.5*sin(phase+TIME*4.),6.));
 }else if(kind==2){
  float k=1.-smoothstep(12.,42.,d);
  VERTEX+=sin(vec3(11.,41.,57.)*seed.a+TIME*2.)*k*72.;
 }else if(kind==3){
  light*=.24+2.*(1.-smoothstep(18.,118.,d))+.65*pow(.5+.5*cos(TIME*6.+MODEL_MATRIX[3].y*.24),4.);
 }else if(kind==4){
  VERTEX.y+=mod(TIME*7.+seed.a,240.)-120.;
 }else if(kind==7){
  VERTEX.z+=(mod(TIME*28.+abs(seed.a),196.)-98.)*sign(seed.a)/length(MODEL_MATRIX[2].xyz);
 }else if(kind==8){
  float drop=mod(TIME*12.+seed.a,21.);
  VERTEX.y-=drop/length(MODEL_MATRIX[1].xyz);
  light*=.28+.61*sin(drop*.4+seed.a)*sin(drop*.4+seed.a);
 }else if(kind==6){
  VERTEX.y+=.12*sin(TIME*5.+seed.a);
  VERTEX.z+=.18*sin(TIME*5.+seed.a);
 }else if(kind==5){
  float t=launch_phase>0. && launch_phase<1. ? launch_phase*1.4 : mod(TIME,2.4);
  VERTEX.y+=min(t*t,6.)*1.2;
  light*=1.-smoothstep(1.9,2.35,t);
 }
}
void fragment(){ ALBEDO=light; }
