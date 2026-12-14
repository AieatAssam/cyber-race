shader_type spatial;
uniform vec4 tint:source_color;
uniform float velocity;
uniform float damage;
varying vec3 local;
void vertex(){local=VERTEX;}
vec2 rnd(vec2 p){return fract(sin(vec2(dot(p,vec2(31.,71.)),dot(p,vec2(7.,91.))))*4375.);}
void fragment(){
 vec2 grid=(local.xz+local.y*.62)*155.;
 float flake=.43;
 if(length(fwidth(grid))<.85){
 flake=1.;
 for(int x=-1;x<=1;x++)for(int y=-1;y<=1;y++){
  vec2 a=vec2(float(x),float(y));
  flake=min(flake,length(a+rnd(floor(grid)+a)-fract(grid)));
 }
 flake=mix(flake,.43,smoothstep(.15,.85,length(fwidth(grid))));
 }
 float rim=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.);
 ALBEDO=mix(tint.rgb,vec3(.09,.42,1.),rim*.65)*(1.-.12*flake);
 CLEARCOAT=1.;
 CLEARCOAT_ROUGHNESS=.022;
 METALLIC=.8;
 ROUGHNESS=.115+flake*.056;
 EMISSION=vec3(.36,.02,.88)*rim*velocity*.16+vec3(1.,.04,.01)*damage+tint.rgb*(.039+.027*rim);
}
