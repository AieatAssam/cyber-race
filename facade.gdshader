shader_type spatial;
render_mode cull_disabled;
varying vec4 data;
varying vec3 wp;
varying vec3 wn;
void vertex(){
 data=INSTANCE_CUSTOM;
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
float hash(vec2 p){ vec3 q=fract(p.xyx*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
uniform sampler2D micro:repeat_enable,filter_linear_mipmap;
uniform float relief=1.;
void fragment(){
 vec2 grid=vec2(dot(wp.xz,normalize(vec2(wn.z,-wn.x)+vec2(.00001)))*(.29+.13*data.w),wp.y/3.85);
 vec2 id=floor(grid);
 vec2 uv=fract(grid);
 float r=hash(id+data.z*112.);
 float blind=hash(vec2(floor(id.x/4.),id.y)+data.z);
 vec3 ray=reflect(normalize(wp-CAMERA_POSITION_WORLD),normalize(wn));
 float skyline=.04+.32*hash(vec2(floor(atan(ray.x,ray.z)*19.),data.z));
 float sky=smoothstep(skyline-.04,skyline+.025,ray.y+r*.016);
 float sun=pow(max(dot(ray,normalize(vec3(-.36,.15,-.92))),0.),12.);
 vec3 reflection=.23*mix(vec3(.026,.065,.12),mix(vec3(.41,.61,.81),vec3(.045,.18,.35),smoothstep(.06,.7,ray.y)),sky);
 reflection+=vec3(1.,.47,.19)*sun*(.14+sky*1.45);
 float trim=step(.91,uv.y)+step(.962,uv.x);
 float slab=step(.82,uv.y)*step(.55,data.w);
 float fin=step(.83,uv.x)*step(data.w,.24);
 float frame=clamp(trim+slab+fin,0.,1.);
 float farfade=smoothstep(190.,620.,distance(wp,CAMERA_POSITION_WORLD));
 frame=mix(frame,.18,farfade);
 vec3 viewdir=normalize(wp-CAMERA_POSITION_WORLD);
 vec3 dir=vec3(dot(viewdir,cross(wn,vec3(0,1,0))),viewdir.y,-abs(dot(viewdir,wn)))+vec3(.00001);
 vec3 room=vec3(uv*2.-1.,1.);
 vec3 hit=(sign(dir)-room)/dir;
 room+=dir*min(hit.x,min(hit.y,hit.z));
 float ceiling=smoothstep(.8,.98,room.y);
 float lit=step(.63+.04*sin(TIME*.85+blind*55.),blind)*step(.17,r)*(1.-frame);
 vec3 lamp=mix(vec3(2.1,1.12,.49),vec3(.44,1.04,1.72),smoothstep(.51,.88,blind*.55+r*.45));
 float strip=step(.91,fract(grid.y/8.))*step(.96,uv.y);
 // Furniture silhouettes at an intermediate depth and a louvred blind at the pane.
 vec2 section=(uv*2.-1.)+dir.xy*(-.67/dir.z);
 float desk=step(abs(section.x-r+.5),.63)*step(abs(section.y+.48),.065);
 float screen=step(abs(section.x-r+.5),.24)*step(abs(section.y+.24),.17);
 float inside=step(max(abs(section.x),abs(section.y)),1.);
 float shades=step(1.22-r*.74,uv.y)*step(.4,blind)*(.55+.43*step(.48,fract(uv.y*24.)));
 float downlight=step(.99,room.y)*step(abs(room.x),.56)*step(abs(room.z+.28),.13);
 float interior=(.09+.32*ceiling+.23*step(room.z,-.99)+downlight*2.2)*(1.-inside*max(desk,screen)*.92)*(1.-shades);
 vec2 walker=section-vec2(sin(TIME*.68+r*47.),-.28);
 float person=max(step(length(walker*vec2(2.8,1.)),.39),step(length(walker-vec2(0.,.43)),.115));
 interior*=1.-person*.94*inside*step(.48,r);
 float streak=hash(vec2(floor(grid.x*46.),floor(grid.y*.25)))*pow(1.-uv.y,3.);
 vec4 pane=vec4(.5,.5,.5,1.);
 if(relief>.5 && length(VERTEX)<110.) pane=texture(micro,grid*1.2);
 float grazing=pow(1.-abs(dot(VIEW,NORMAL)),3.);
 float wash=pow(1.-fract(grid.y*.125),5.)*(.4+.6*cos(grid.x*1.57));
 float rib=step(.945,uv.x)-step(.976,uv.x)*2.;
 NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*((cross(wn,vec3(0.,1.,0.))*rib*.38+vec3(0.,step(.885,uv.y)*.22,0.))*(1.-farfade)));
 ALBEDO=mix(vec3(.015,.033,.049),mix(vec3(.07,.088,.12),vec3(.12,.098,.085),data.w),frame)*(1.-streak*.41);
 AO=pane.a*(1.-frame*.34-streak*.14);
 NORMAL=normalize(NORMAL+vec3(streak*.03,0.,0.)+vec3(pane.rg-.5,0.)*.18);
 ROUGHNESS=.098+.23*(pane.b-.5)+frame*.33+streak*.19;
 METALLIC=.71-.25*frame;
 EMISSION=reflection*(.16+.64*grazing)*(1.-frame*.94)+lamp*lit*mix(interior,.21,farfade)*(1.-grazing*.72)+vec3(.16,.58,.85)*strip*.56+mix(vec3(.015,.1,.23),vec3(.32,.08,.015),data.w)*wash;
}
