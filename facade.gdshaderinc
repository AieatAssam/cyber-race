varying vec4 data;
varying vec3 wp;
varying vec3 wn;
uniform sampler2D micro:repeat_enable,filter_linear_mipmap_anisotropic;
uniform float relief=1.;
#include "res://coverage.gdshaderinc"
void vertex(){
 data=INSTANCE_CUSTOM;
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
float hash(vec2 p){ vec3 q=fract(p.xyx*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
void fragment(){
#ifdef DITHERED
 if(lod_hidden(FRAGCOORD.xy,CAMERA_POSITION_WORLD))discard;
#endif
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
 // Neighbouring windows share a tenant, so rooms light up in runs along a floor.
 float tenant=hash(vec2(floor(id.x/(2.+floor(5.*data.z))),id.y)+data.z);
 vec3 ray=reflect(normalize(wp-CAMERA_POSITION_WORLD),normalize(wn));
 float phase=atan(ray.x,ray.z)*19.;
 float skyline=.04+.32*mix(hash(vec2(floor(phase),data.z)),hash(vec2(floor(phase)+1.,data.z)),smoothstep(.87,1.,fract(phase)));
 float sky=smoothstep(skyline-.04,skyline+.025,ray.y+r*.016);
 float sun=pow(max(dot(ray,normalize(vec3(-.36,.15,-.92))),0.),12.);
 vec3 reflection=.23*mix(vec3(.026,.065,.12),mix(vec3(.41,.61,.81),vec3(.045,.18,.35),smoothstep(.06,.7,ray.y)),sky);
 reflection+=vec3(1.,.47,.19)*sun*(.14+sky*1.45);
 reflection+=(1.-sky)*mix(vec3(.02,.35,.61),vec3(.69,.06,.21),data.z)*pow(.5+.5*cos(phase*2.5),5.)*smoothstep(.0,.5,.5+.5*sin(ray.y*21.+phase))*.7;
 float farfade=max(smoothstep(160.,490.,length(VERTEX)),smoothstep(.105,.51,length(fwidth(grid))));
 float slab=band(-grid.y,.075+.115*step(.45,data.w));
 float pier=band(-grid.x,.038+.13*step(data.w,.24));
 // Wide openings carry thinner mullions and a transom above head height.
 float split=2.+step(.5,data.z)+step(.76,suite);
 float bars=max(band(-grid.x*split,.013*split),band(grid.y-.70,.018));
 // Floor lines and lit rooms stay readable until they pass under a pixel or two.
 float merged=smoothstep(.25,.8,length(fwidth(grid)));
 float frame=mix(max(max(slab,pier),bars*.9*(1.-farfade)),.22,merged);
 float lit=smoothstep(.50+.14*data.w,.56+.14*data.w,tenant)*smoothstep(.15,.19,r);
 vec3 lamp=mix(vec3(1.32,.80,.42),mix(vec3(1.12,.95,.75),vec3(.70,.92,1.12),step(.86,tenant)),step(.70,tenant))*(.32+1.05*fract(r*5.3+tenant*3.));
 vec3 interior=vec3(0.);
 // Most rooms are dark, far off or behind the frame: furnish only the ones that show.
 if(lit*(1.-frame)*(1.-farfade)>.004){
  vec3 viewdir=normalize(wp-CAMERA_POSITION_WORLD);
  vec3 dir=vec3(dot(viewdir,cross(wn,vec3(0,1,0))),viewdir.y,-abs(dot(viewdir,wn)))+vec3(.00001);
  dir.z*=.56+.87*suite;
  vec3 pane_at=vec3(uv*2.-1.,1.);
  vec3 hit=(sign(dir)-pane_at)/dir;
  float reach=min(hit.x,min(hit.y,hit.z));
  vec3 room=pane_at+dir*reach;
  // Room finishes: carpet, painted side walls, back wall with door and shelving, tiled ceiling.
  float flat_y=step(hit.y,reach);
  float back=step(hit.z,reach)*(1.-flat_y);
  float up=step(0.,dir.y)*flat_y;
  vec3 finish=mix(vec3(.62,.56,.50),mix(vec3(.50,.47,.45),vec3(.42,.27,.17),step(.7,tenant)),back);
  finish=mix(finish,mix(vec3(.17,.13,.11),vec3(.82,.80,.76),up),flat_y);
  float door=edge_aa(abs(room.x-.9+1.5*r),.17)*edge_aa(room.y,.48)*back;
  float shelf=back*edge_aa(abs(room.x+.35-.9*r),.38)*step(.5,fract(r*7.));
  finish*=1.-.62*door-shelf*(.25+.5*band(room.y*2.5+.1,.28)*(.4+.6*hash(floor(room.xy*vec2(15.,2.5)))));
  // One soft ceiling fixture: inverse-square falloff, dark in the corners.
  vec3 lamp_at=room-vec3(0.,.92,-.12);
  float glow=.10+.62/(.55+dot(lamp_at,lamp_at));
  vec3 edge=abs(room);
  float corner=edge.x+edge.y+edge.z-max(edge.x,max(edge.y,edge.z))-min(edge.x,min(edge.y,edge.z));
  glow*=1.-.55*smoothstep(.55,1.,corner);
  float fixture=up*max(edge_aa(edge.x,.62)*edge_aa(abs(room.z+.12),.07),.6*edge_aa(edge.x,.62)*edge_aa(abs(room.z-.6),.05));
  // Furniture on a plane two thirds of the way in: desk, chair back, monitor, planter and sometimes a person.
  vec2 section=pane_at.xy+dir.xy*(-1.34/dir.z);
  float inside=edge_aa(max(abs(section.x),abs(section.y)),1.);
  float at=section.x-r*1.1+.55;
  float desk=max(edge_aa(abs(at),.52)*edge_aa(abs(section.y+.40),.035),edge_aa(abs(abs(at)-.47),.03)*edge_aa(section.y,-.40));
  desk=max(desk,edge_aa(length((vec2(at-.16,section.y+.42))*vec2(1.,.62)),.15));
  float screen=edge_aa(abs(at+.16),.17)*edge_aa(abs(section.y+.22),.10);
  vec2 bush=vec2(section.x+.78-1.5*step(.5,r),section.y+.42);
  float plant=edge_aa(length(bush*vec2(1.5,.8))+.05*sin(atan(bush.y,bush.x)*9.),.21)*step(.4,fract(r*13.));
  vec2 walker=section-vec2(.8*sin(TIME*.12+r*47.),-.36);
  float person=max(edge_aa(length(walker*vec2(2.6,.92)),.38),edge_aa(length((walker-vec2(0.,.52))*vec2(1.15,1.)),.105))*step(.62,fract(r*29.));
  interior=finish*glow;
  float solid=inside*max(max(desk,plant),person);
  interior=mix(interior,mix(vec3(.12,.085,.06),vec3(.05,.085,.03),plant*(1.-desk))*(.55+.75*smoothstep(-.7,.3,section.y)),solid*.93);
  interior+=vec3(1.7)*fixture*(1.-solid)+inside*screen*vec3(.18,.34,.48)*(1.-person);
  // Blinds and curtains glow with the light behind them.
  float drop=edge_aa(1.18-r*.8,uv.y)*step(tenant,.72);
  float curtain=(edge_aa(uv.x,.30*r)+edge_aa(1.-uv.x,.22*r))*step(.47,suite);
  float weave=.80+.20*band(-grid.y*24.,.52);
  interior=mix(interior,vec3(.36,.31,.25)*mix(weave,.72+.28*cos(grid.x*75.),curtain),clamp(max(drop,curtain),0.,1.)*.9);
 }
 // The frame stands proud of the glass and shades the top and sides of each opening.
 float reveal=smoothstep(0.,.11,1.-uv.y-.07)*smoothstep(0.,.05,uv.x)*smoothstep(0.,.05,1.-uv.x);
 float streak=hash(vec2(floor(grid.x*46.),floor(grid.y*.25)))*pow(1.-uv.y,3.);
 streak=mix(streak,.125,smoothstep(.005,.03,fwidth(grid.x)));
 vec4 pane=vec4(.5,.5,.5,1.);
 if(relief>.5 && length(VERTEX)<110.) pane=texture(micro,grid*1.2);
 float grazing=pow(1.-abs(dot(VIEW,NORMAL)),3.);
 float wash=pow(1.-fract(grid.y*.125),5.)*(.4+.6*cos(grid.x*1.57));
 float strip=band(-grid.y/8.,.005);
 float rib=band(-grid.x,.055)-band(-grid.x,.024)*2.;
 float mullion=band(-grid.y,.115);
 NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*((cross(wn,vec3(0.,1.,0.))*rib*.38+vec3(0.,mullion*.22,0.))*(1.-farfade)));
 // Each tower has its own skin: dark bronze, graphite, brushed alloy or pale stone.
 float tone=fract(data.z*7.3+data.w*3.1);
 vec3 skin=mix(mix(vec3(.10,.075,.055),vec3(.07,.088,.12),step(.28,tone)),mix(vec3(.26,.27,.29),vec3(.36,.33,.29),step(.80,tone)),step(.55,tone));
 float grime=1.-.45*fract(streak*3.)*smoothstep(.4,0.,uv.y)-.25*hash(id.yy+data.z);
 ALBEDO=mix(vec3(.015,.033,.049),skin*grime,frame)*(1.-streak*(.21+.62*data.z));
 AO=pane.a*(1.-frame*.34-streak*.14);
 NORMAL=normalize(NORMAL+vec3(streak*.03,0.,0.)+vec3(pane.rg-.5,0.)*.18);
 vec2 facade_slope=pane.rg*.18+vec2(rib*.38,mullion*.22)*(1.-farfade)+vec2(streak*.03,0.);
 ROUGHNESS=slope_roughness(facade_slope,max(.13+.2*farfade,.12+.23*(pane.b-.5)+frame*.33+streak*.19));
 ROUGHNESS=max(ROUGHNESS,clamp(length(fwidth(NORMAL))*.65,0.,.55));
 METALLIC=.71-.25*frame-.3*frame*step(.80,tone);
 vec3 lights=mix(lamp*interior*lit*reveal*(1.-frame),mix(lamp*lit*.30*(1.-frame),vec3(.064,.053,.047),merged),farfade);
 EMISSION=reflection*(.25+.69*grazing)*(1.-frame*.94)+lights*(1.-grazing*.72)+mix(vec3(.12,.53,.87),vec3(1.,.19,.054),step(.59,data.w))*strip*smoothstep(.32,.86,suite)+mix(vec3(.015,.1,.23),vec3(.32,.08,.015),data.w)*mix(wash,.067,farfade);
}
