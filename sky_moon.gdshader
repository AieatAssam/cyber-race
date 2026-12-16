shader_type sky;
// Airless sky: black with real stars, a hard white sun disc and Earth in its phase.
uniform sampler2D stars:source_color,filter_linear_mipmap;
uniform sampler2D earth:source_color,filter_linear_mipmap;
uniform vec3 earth_dir=vec3(.5,.38,-.78);
uniform float earth_size=.052;
void sky(){
 vec3 d=EYEDIR;
 vec2 uv=vec2(atan(d.x,d.z)/6.2831853+.5,acos(clamp(d.y,-1.,1.))/3.1415927);
 vec3 col=texture(stars,uv).rgb*.9;
 // Stars wash out near the sun's glare but are not hidden by air.
 vec3 sd=LIGHT0_DIRECTION;
 float cs=dot(d,sd);
 col*=smoothstep(.985,.9,cs)*.8+.2;
 col+=LIGHT0_COLOR*(smoothstep(.99993,.99997,cs)*9.+pow(max(cs,0.),4000.)*.6+pow(max(cs,0.),300.)*.04);
 vec3 e=normalize(earth_dir);
 float ce=dot(d,e);
 float r=acos(clamp(ce,-1.,1.))/earth_size;
 if(r<1.){
  vec3 up=vec3(0.,1.,0.);
  vec3 ex=normalize(cross(up,e));
  vec3 ey=cross(e,ex);
  vec2 p=vec2(dot(d-e*ce,ex),dot(d-e*ce,ey))/sin(earth_size);
  float z=sqrt(max(0.,1.-dot(p,p)));
  vec3 nrm=normalize(-e*z+ex*p.x+ey*p.y);
  vec2 euv=vec2(atan(nrm.x,nrm.z)/6.2831853+.5+TIME*.0005,acos(clamp(nrm.y,-1.,1.))/3.1415927);
  float lit=clamp(dot(nrm,sd)*1.4+.15,0.,1.);
  vec3 alb=texture(earth,euv).rgb;
  col=alb*lit*1.6+vec3(.25,.45,1.)*pow(1.-z,3.)*1.2*lit+alb*.012;
 }
 if(d.y<0.) col=vec3(.004);
 COLOR=col;
}
