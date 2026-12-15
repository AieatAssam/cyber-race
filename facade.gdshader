shader_type spatial;
render_mode cull_disabled;
varying vec4 data;
varying vec3 wp;
varying vec3 wn;
#include "res://coverage.gdshaderinc"
void vertex(){
 data=INSTANCE_CUSTOM;
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
float hash(vec2 p){ vec3 q=fract(p.xyx*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
uniform sampler2D micro:repeat_enable,filter_linear_mipmap_anisotropic;
uniform float relief=1.;
#include "res://lod.gdshaderinc"
void fragment(){
 if(lod_hidden(FRAGCOORD.xy,CAMERA_POSITION_WORLD))discard;
 vec2 grid=vec2(dot(wp.xz,normalize(vec2(wn.z,-wn.x)+vec2(.00001)))*(.235+.125*data.w+.096*data.z),wp.y/(3.5+data.z));
 // Group windows in staggered suites with occasional double-height lobbies.
 float storey=floor(grid.y);
 float suite=hash(vec2(floor(storey*.25),data.w*71.+data.z*49.));
 grid.x*=(.72+floor(suite*4.)*.16)*mix(1.,.52,step(.76,suite));
 grid.y+=data.z*4.;
 grid.x+=floor(storey*.25)*step(.55,data.z)*.5;
 grid.y-=.28*sin(grid.y*.785+data.w*6.);
 vec2 id=floor(grid);
 vec2 uv=fract(grid);
 float r=hash(id+data.z*112.);
 float blind=hash(vec2(floor(id.x/(2.+floor(5.*data.z))),id.y)+data.z);
 vec3 ray=reflect(normalize(wp-CAMERA_POSITION_WORLD),normalize(wn));
 float phase=atan(ray.x,ray.z)*19.;
 float skyline=.04+.32*mix(hash(vec2(floor(phase),data.z)),hash(vec2(floor(phase)+1.,data.z)),smoothstep(.87,1.,fract(phase)));
 float sky=smoothstep(skyline-.04,skyline+.025,ray.y+r*.016);
 float sun=pow(max(dot(ray,normalize(vec3(-.36,.15,-.92))),0.),12.);
 vec3 reflection=.23*mix(vec3(.026,.065,.12),mix(vec3(.41,.61,.81),vec3(.045,.18,.35),smoothstep(.06,.7,ray.y)),sky);
 reflection+=vec3(1.,.47,.19)*sun*(.14+sky*1.45);
 reflection+=(1.-sky)*mix(vec3(.02,.35,.61),vec3(.69,.06,.21),data.z)*band(phase*.4,.18)*band(ray.y*8.,.32);
 float trim=band(-grid.y,.09)+band(-grid.x,.038);
 float slab=band(-grid.y,.18)*edge_aa(.55,data.w);
 float fin=band(-grid.x,.17)*edge_aa(data.w,.24);
 float frame=clamp(trim+slab+fin,0.,1.);
 float farfade=max(smoothstep(160.,490.,length(VERTEX)),smoothstep(.105,.51,length(fwidth(grid))));
 frame=mix(frame,.18,farfade);
 vec3 viewdir=normalize(wp-CAMERA_POSITION_WORLD);
 vec3 dir=vec3(dot(viewdir,cross(wn,vec3(0,1,0))),viewdir.y,-abs(dot(viewdir,wn)))+vec3(.00001);
 dir.z*=.56+.87*suite;
 vec3 room=vec3(uv*2.-1.,1.);
 vec3 hit=(sign(dir)-room)/dir;
 room+=dir*min(hit.x,min(hit.y,hit.z));
 float ceiling=smoothstep(.8,.98,room.y);
 float lit=smoothstep(.53+.17*data.w,.59+.17*data.w,blind-.04*sin(TIME*.85+blind*55.))*smoothstep(.15,.19,r)*(1.-frame);
 vec3 lamp=mix(vec3(2.1,1.12,.49),vec3(.44,1.04,1.72),smoothstep(.51,.88,blind*.55+r*.45));
 float strip=band(-grid.y/8.,.005);
 // Furniture silhouettes at an intermediate depth and a louvred blind at the pane.
 vec2 section=(uv*2.-1.)+dir.xy*(-.67/dir.z);
 float desk=edge_aa(abs(section.x-r+.5),.63)*edge_aa(abs(section.y+.48),.065);
 float screen=edge_aa(abs(section.x-r+.5),.24)*edge_aa(abs(section.y+.24),.17);
 float inside=edge_aa(max(abs(section.x),abs(section.y)),1.);
 float shades=edge_aa(1.22-r*.74,uv.y)*edge_aa(.4,blind)*(.55+.43*band(-grid.y*24.,.52));
 float curtain=edge_aa(uv.x,.39*r)*edge_aa(.47,suite);
 float pleat=.51+.22*band(grid.x*13.,.59);
 shades=max(shades,curtain*pleat);
 float downlight=edge_aa(.99,room.y)*edge_aa(abs(room.x),.56)*edge_aa(abs(room.z+.28),.13);
 float interior=(.09+.42*ceiling+.32*edge_aa(room.z,-.99)+downlight*2.2)*(1.-inside*max(desk,screen)*.92)*(1.-shades);
 vec2 walker=section-vec2(sin(TIME*.68+r*47.),-.28);
 float person=max(edge_aa(length(walker*vec2(2.8,1.)),.39),edge_aa(length(walker-vec2(0.,.43)),.115));
 float alcove=edge_aa(abs(room.x),.74)*edge_aa(abs(room.y-.12),.52)*edge_aa(room.z,-.985);
 float shelf=band(room.y*3.,.14)*edge_aa(.985,abs(room.x));
 interior+=.32*alcove*step(.43,r)+.22*shelf*(1.-farfade);
 interior+=.19*curtain*pleat+.38*inside*screen*edge_aa(.62,r);
 interior*=1.-person*.94*inside*edge_aa(.48,r);
 float streak=hash(vec2(floor(grid.x*46.),floor(grid.y*.25)))*pow(1.-uv.y,3.);
 streak=mix(streak,.125,smoothstep(.005,.03,fwidth(grid.x)));
 vec4 pane=vec4(.5,.5,.5,1.);
 if(relief>.5 && length(VERTEX)<110.) pane=texture(micro,grid*1.2);
 float grazing=pow(1.-abs(dot(VIEW,NORMAL)),3.);
 float wash=pow(1.-fract(grid.y*.125),5.)*(.4+.6*cos(grid.x*1.57));
 float rib=band(-grid.x,.055)-band(-grid.x,.024)*2.;
 float mullion=band(-grid.y,.115);
 NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*((cross(wn,vec3(0.,1.,0.))*rib*.38+vec3(0.,mullion*.22,0.))*(1.-farfade)));
 ALBEDO=mix(vec3(.015,.033,.049),mix(vec3(.07,.088,.12),vec3(.12,.098,.085),data.w),frame)*(1.-streak*(.21+.62*data.z));
 AO=pane.a*(1.-frame*.34-streak*.14);
 NORMAL=normalize(NORMAL+vec3(streak*.03,0.,0.)+vec3(pane.rg-.5,0.)*.18);
 vec2 facade_slope=pane.rg*.18+vec2(rib*.38,mullion*.22)*(1.-farfade)+vec2(streak*.03,0.);
 ROUGHNESS=slope_roughness(facade_slope,max(.13+.2*farfade,.12+.23*(pane.b-.5)+frame*.33+streak*.19));
 ROUGHNESS=max(ROUGHNESS,clamp(length(fwidth(NORMAL))*.65,0.,.55));
 METALLIC=.71-.25*frame;
 EMISSION=reflection*(.25+.69*grazing)*(1.-frame*.94)+mix(lamp*lit*interior,vec3(.064,.053,.047),farfade)*(1.-grazing*.72)+mix(vec3(.12,.53,.87),vec3(1.,.19,.054),step(.59,data.w))*strip*smoothstep(.32,.86,suite)+mix(vec3(.015,.1,.23),vec3(.32,.08,.015),data.w)*mix(wash,.067,farfade);
}
