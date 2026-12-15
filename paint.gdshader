shader_type spatial;
uniform vec4 tint:source_color;
uniform float velocity;
uniform float damage;
uniform float impact_flash = 0.0;
uniform vec4 zone_damage = vec4(0.0); // x=left, y=right, z=front, w=rear
uniform float hull_damage = 0.0;
varying vec3 local;
varying float local_scar;

vec2 rnd(vec2 p){return fract(sin(vec2(dot(p,vec2(31.,71.)),dot(p,vec2(7.,91.))))*4375.);}
float hash13(vec3 p){
 p=fract(p*.1031);
 p+=dot(p,p.zyx+31.32);
 return fract((p.x+p.y)*p.z);
}
float zone_weight(vec3 p){
 float left_w=smoothstep(.40,1.05,p.x)*zone_damage.x;
 float right_w=smoothstep(.40,1.05,-p.x)*zone_damage.y;
 float front_w=smoothstep(1.00,2.30,p.z)*zone_damage.z;
 float rear_w=smoothstep(1.10,2.35,-p.z)*zone_damage.w;
 float shield=(1.-smoothstep(.26,.44,p.y))*smoothstep(-.54,-.36,p.y);
 return clamp(max(max(left_w,right_w),max(front_w,rear_w)),0.,1.)*shield;
}
void vertex(){
 local=VERTEX;
 float zw=zone_weight(VERTEX);
 local_scar=zw;
 if(zw>.005){
  float crease=abs(sin(VERTEX.z*9.5+VERTEX.x*7.2)*cos(VERTEX.y*12.0));
  float dent=(.028+.052*crease)*zw;
  vec3 inward=normalize(vec3(-VERTEX.x*.85,-.22,-VERTEX.z*.35));
  VERTEX+=inward*dent;
  NORMAL=normalize(NORMAL+vec3(sin(VERTEX.z*19.)*zw*.32,cos(VERTEX.x*17.)*zw*.22,0.));
 }
}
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
 float streak=sin(local.z*26.+local.y*19.)*cos(local.x*11.+local.z*7.);
 float scrape=smoothstep(.42,.82,streak*.5+.5+local_scar*.62)*smoothstep(.08,.45,local_scar+hull_damage*.28);
 float chip=smoothstep(.58,.88,hash13(floor(local*24.)))*smoothstep(.15,.65,local_scar);
 float scorch=smoothstep(.18,.88,local_scar)*(.55+.45*sin(local.z*14.));
 vec3 base_col=mix(tint.rgb,vec3(.09,.42,1.),rim*.65)*(1.-.12*flake);
 vec3 bare_metal=mix(vec3(.07,.08,.10),vec3(.44,.48,.52),chip);
 base_col=mix(base_col,bare_metal,clamp(scrape*.78+chip*.55,0.,1.));
 base_col*=1.-.38*scorch;
 ALBEDO=base_col;
 CLEARCOAT=clamp(1.-scrape*1.2-chip,0.,1.);
 CLEARCOAT_ROUGHNESS=.022+scrape*.24;
 METALLIC=mix(.8,.45,scrape);
 ROUGHNESS=clamp(.115+flake*.056+scrape*.48+scorch*.20,0.08,0.88);
 float flash=max(damage,impact_flash)*(0.45+0.95*local_scar);
 vec3 scar_ember=vec3(1.15,.18,.02)*flash+vec3(.75,.14,.02)*impact_flash*scorch;
 EMISSION=vec3(.36,.02,.88)*rim*velocity*.16*(1.-scrape*.6)+scar_ember+tint.rgb*(.039+.027*rim)*(1.-scrape);
}
