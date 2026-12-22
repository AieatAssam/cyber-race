shader_type spatial;
uniform vec4 tint:source_color;
uniform vec4 accent:source_color=vec4(.19,.78,1.,1.);
uniform int edition=0;
uniform float velocity;
uniform float damage;
uniform float impact_flash = 0.0;
uniform vec4 zone_damage = vec4(0.0); // x=left, y=right, z=front, w=rear
uniform float hull_damage = 0.0;
instance uniform vec3 panel_origin = vec3(0.);
uniform float rebuild = -1.;
uniform bool quiet_fx = false;
varying vec3 local;
varying float local_scar;

vec2 rnd(vec2 p){return fract(sin(vec2(dot(p,vec2(31.,71.)),dot(p,vec2(7.,91.))))*4375.);}
float hash13(vec3 p){
 p=fract(p*.1031);
 p+=dot(p,p.zyx+31.32);
 return fract((p.x+p.y)*p.z);
}
float vn(vec3 p){
 vec3 i=floor(p),f=fract(p); f=f*f*(3.-2.*f);
 vec4 a=vec4(hash13(i),hash13(i+vec3(1.,0.,0.)),hash13(i+vec3(0.,1.,0.)),hash13(i+vec3(1.,1.,0.)));
 vec4 b=vec4(hash13(i+vec3(0.,0.,1.)),hash13(i+vec3(1.,0.,1.)),hash13(i+vec3(0.,1.,1.)),hash13(i+vec3(1.)));
 vec4 c=mix(a,b,f.z);
 return mix(mix(c.x,c.y,f.x),mix(c.z,c.w,f.x),f.y);
}
// Sheet metal takes a blow as a few broad pans with a creased rim, never as ripples.
float pan(vec3 p){
 float n=vn(p*vec3(2.6,3.1,1.9)+vec3(5.3,1.7,9.1));
 return smoothstep(.46,.68,n)+.35*smoothstep(.55,.66,vn(p*5.3+vec3(2.1)));
}
float zone_weight(vec3 p){
 float left_w=smoothstep(.40,1.05,p.x)*zone_damage.x;
 float right_w=smoothstep(.40,1.05,-p.x)*zone_damage.y;
 float front_w=smoothstep(1.00,2.30,p.z)*zone_damage.z;
 float rear_w=smoothstep(1.10,2.35,-p.z)*zone_damage.w;
 float shield=1.-smoothstep(1.,1.32,p.y);
 return clamp(max(max(left_w,right_w),max(front_w,rear_w)),0.,1.)*shield;
}
void vertex(){
 local=VERTEX+panel_origin;
 float zw=zone_weight(local);
 if(rebuild>=0.){
  float scan=local.z+mix(-3.,3.,rebuild);
  zw*=1.-.55*smoothstep(-.24,.24,scan);
 }
 local_scar=zw;
 if(zw>.005){
  float bend=.085*smoothstep(.22,.85,zw);
  vec3 inward=normalize(vec3(-local.x*.85,-.22,-local.z*.35));
  float d=pan(local);
  vec3 grad=(vec3(pan(local+vec3(.02,0.,0.)),pan(local+vec3(0.,.02,0.)),pan(local+vec3(0.,0.,.02)))-d)*50.*bend;
  VERTEX+=inward*d*bend;
  grad-=NORMAL*dot(grad,NORMAL);
  NORMAL=normalize(NORMAL-grad*dot(inward,NORMAL));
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
 float wear=clamp(local_scar*1.4+hull_damage*.48,0.,1.);
 float scrape=0.,chip=0.,scorch=0.;
 if(wear>.02){
  // Scratches run fore and aft, the way a wall or another car drags past, in broken patches.
  float lat=local.y*1.1+abs(local.x);
  float patchy=smoothstep(.62-.3*wear,.86-.3*wear,vn(vec3(lat*4.5,local.z*1.7,3.)));
  float fine=1.-smoothstep(.2,.7,fwidth(lat*95.));
  float hair=vn(vec3(lat*95.,local.z*1.3,11.));
  float gouge=vn(vec3(lat*26.+.4*sin(local.z*3.),local.z*.9,17.));
  scrape=patchy*max(mix(.3,smoothstep(.56,.72,hair),fine),smoothstep(.68,.78,gouge))*smoothstep(.03,.4,wear);
  chip=smoothstep(.70,.80,vn(local*31.))*patchy*smoothstep(.2,.7,local_scar);
  scorch=smoothstep(.3,1.,wear)*smoothstep(.35,.75,vn(local*vec3(2.3,2.8,1.4)+vec3(8.)));
 }
 vec3 pearl=mix(vec3(.32,.53,.86),accent.rgb,.58);
 vec3 base_col=mix(tint.rgb,pearl,rim*.12)*(1.-.12*flake);
 // Flakes turn away at a glance. The metal stays rough: a sharp mirror under the lacquer reads as clear glass.
 float pale=min(tint.r,min(tint.g,tint.b));
 base_col*=mix(1.,.74,pale)*(1.-.5*rim);
 vec3 bare_metal=mix(vec3(.07,.08,.10),vec3(.44,.48,.52),chip);
 base_col=mix(base_col,bare_metal,clamp(scrape*.78+chip*.55,0.,1.));
 base_col*=1.-.62*scorch;
 // A pair of fine coachlines follows the shell, worn through by scrapes.
 float rail=abs(local.x);
 float aa=max(fwidth(local.x),.0005);
 float line=min(abs(rail-.36)-.018,abs(rail-.406)-.005);
 float stripe=(1.-smoothstep(-aa,aa,line))*(1.-smoothstep(.024,.085,aa));
 stripe*=smoothstep(.0,.15,local.y)*(1.-scrape);
 // Graphite saddle with a machined shoulder and a narrow anodised edge.
 float contour=rail-.72-.11*smoothstep(-1.9,1.6,local.z)+.15*(local.y-.7);
 if(edition==1) contour=rail-.22-.19*smoothstep(-1.8,1.2,local.z);
 if(edition==2) contour=abs(local.x+.28)-.12;
 if(edition==3) contour=rail-.86+.08*abs(local.z);
 if(edition==4) contour=rail-.63+.27*sin(local.z*1.2);
 if(edition==5) contour=rail-.41-.17*abs(local.z);
 float feather=max(fwidth(contour),.002);
 float intact=(1.-wear)*smoothstep(.19,.46,local.y);
 float insert=(1.-smoothstep(.046-feather,.046+feather,abs(contour)))*intact;
 float trim=(1.-smoothstep(.009-feather,.009+feather,abs(contour-.063)))*intact;
 float weave=sin(local.x*380.)*sin(local.z*308.)*(1.-smoothstep(.003,.014,feather));
 base_col=mix(base_col,vec3(.021,.032,.048)+.009*weave,insert*.92);
 // Shut lines: doors, bonnet and rear deck. A 5 mm gap that thins out with distance.
 float flank=smoothstep(.70,.74,rail)*step(local.y,.86);
 float door=max(abs(local.z-.06)-.70+.16*(local.y-.55),max(.33-local.y,local.y-.80));
 float bonnet=max(rail-.60-.05*local.z,1.02-local.z);
 float deck=max(rail-.52,local.z+1.02);
 float gap=flank>.5?door:(local.y>.42?(local.z>0.?bonnet:deck):1.);
 float gap_aa=max(fwidth(gap),.0004);
 gap=abs(gap);
 float cut=(1.-smoothstep(.0025,.0025+gap_aa,gap))*min(1.,.005/gap_aa)*step(gap_aa,.05)*step(local.y,.95)*step(length(panel_origin.xz),1.);
 base_col*=1.-.9*cut;
 ALBEDO=mix(base_col,vec3(.48,.59,.68),stripe*.53);
 ALBEDO=mix(ALBEDO,accent.rgb,trim);

 CLEARCOAT=clamp(1.-scrape*1.2-chip-cut,0.,1.);
 // Broaden small specular highlights on curved panels at distance.
 vec3 nx=dFdx(NORMAL),ny=dFdy(NORMAL);
 float variance=min(.032,.16*(dot(nx,nx)+dot(ny,ny)));
 CLEARCOAT_ROUGHNESS=sqrt(.0016+variance)+scrape*.24;
 METALLIC=mix(.78,.45,scrape)*(1.-cut);
 ROUGHNESS=clamp(.40+flake*.08+scrape*.48+scorch*.20,0.08,0.88);
 ROUGHNESS=sqrt(ROUGHNESS*ROUGHNESS+variance);
 float flash=max(damage,impact_flash)*(0.45+0.95*local_scar);
 vec3 scar_ember=vec3(1.15,.18,.02)*flash+vec3(.75,.14,.02)*impact_flash*scorch;
 if(quiet_fx) scar_ember*=.22;
 vec3 repair_light=vec3(0.);
 if(rebuild>=0.){
  float scan=local.z+mix(-3.,3.,rebuild);
  vec2 tile=vec2(local.x+local.y*.5,local.z)*6.;
  tile.x+=floor(tile.y)*.5;
  vec2 seam=abs(fract(tile)-.5);
  float lattice=smoothstep(.40,.48,max(seam.x,seam.y));
  float envelope=smoothstep(0.,.09,rebuild)*(1.-smoothstep(.89,1.,rebuild));
  repair_light=vec3(.04,1.8,3.7)*envelope*(exp(-abs(scan)*9.)*2.+lattice*(.16+.9*exp(-abs(scan)*1.6)));
  if(quiet_fx) repair_light*=.32;
 }
 // Short, broken discharge paths follow the distressed panels.
 if(!quiet_fx && (wear>.32 || rebuild>=0.)){
  float tick=floor(TIME*14.);
  float path=local.x+.45*local.y+.038*sin(local.z*44.+tick)+.073*sin(local.z*17.-tick);
  float arc=abs(fract(path*1.8+hash13(vec3(tick)))-.5);
  float gate=step(.68,hash13(vec3(floor(path*1.8+hash13(vec3(tick))),floor(local.z*1.25),tick)));
  repair_light+=vec3(.32,2.3,5.)*(1.-smoothstep(.005,.065,arc))*gate*smoothstep(.32,.68,wear);
 }
 EMISSION=accent.rgb*trim*(.45+.55*velocity)+repair_light+vec3(.14,.39,.66)*rim*(.01+.02*velocity)*(1.-scrape*.6)+scar_ember+tint.rgb*(.012+.01*rim)*(1.-scrape)*(1.-cut);
}
