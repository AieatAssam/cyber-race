shader_type spatial;
// Preserve terrain. COLOR = forest floor, meadow, wetness near water, snow bias.
// UV.x = canyon weight: rock and scree there take the sandstone of the cliff scans. UV.y = depth in a couloir, below 0 on a sharp summit.
// Slope picks rock (two-plane triplanar), height and bias pick snow, wet ground
// turns to mud. Every scan is sampled at a near and a far scale and tinted by a
// macro field so no tile repeats in view. Normals are perturbed in world space.
uniform sampler2D forest_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D forest_n:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D meadow_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D meadow_n:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D rock_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D rock_n:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_n:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D mud_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D mud_n:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D snow_a:source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D snow_n:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D macro:repeat_enable,filter_linear_mipmap;
uniform sampler2D macro_n:repeat_enable,filter_linear_mipmap_anisotropic;
uniform float snowline=455.;
uniform vec3 sun_dir=vec3(0.,1.,0.);
uniform vec4 wet_top[8];
uniform vec4 wet_bot[8];
uniform int wet_count=0;
uniform bool distant=false; // land past the view range: its woods are painted, not planted
// Spray-soaked rock beside each fall: 1 on the sheet's line, 0 a fall-width away.
float soak(vec3 p){
 float w=0.;
 for(int i=0;i<wet_count;i++){
  vec3 a=wet_top[i].xyz,b=wet_bot[i].xyz,ab=b-a;
  float t=clamp(dot(p-a,ab)/dot(ab,ab),0.,1.);
  vec3 v=p-a-ab*t;
  // The wall stands well proud of the straight line in places, so depth counts for less than distance to the side.
  float side=dot(v,normalize(vec3(ab.z,0.,-ab.x)+1e-4));
  float gap=sqrt(side*side+.1*max(dot(v,v)-side*side,0.));
  w=max(w,(1.-smoothstep(wet_top[i].w*.3,wet_top[i].w,gap))*smoothstep(a.y+1.,a.y-8.,p.y));
 }
 return w;
}
varying vec3 wp;
varying vec3 wn;
varying float snowy;
varying float canyon;
varying float gully;
void vertex(){wp=VERTEX;wn=NORMAL;gully=UV.y;canyon=UV.x;}
vec2 nxy(sampler2D t,vec2 uv){return texture(t,uv).xy*2.-1.;}
float hash(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
const vec2 GRAIN=vec2(.012,.019); // the far scan keeps the near one's lie, so its grain runs with the beds
void fragment(){
 vec3 n=normalize(wn);
 float dist=length(VERTEX);
 float far=smoothstep(18.,110.,dist);
 float mv=texture(macro,wp.xz*.0019).r;
 float mv2=texture(macro,wp.xz*.0127+.37).r;
 float mv3=texture(macro,wp.xz*.071+.61).r;
 // 4 m tiles underfoot, 26 m tiles in the distance, rotated so the two never line up.
 vec2 uv=wp.xz*.25,uv2=mat2(vec2(.8,.6),vec2(-.6,.8))*wp.xz*.038;
 vec3 forest=mix(texture(forest_a,uv).rgb,texture(forest_a,uv2).rgb,far);
 vec3 meadow=mix(texture(meadow_a,uv).rgb,texture(meadow_a,uv2).rgb,far*.75);
 // Tussocks: the clumped light and shade of long grass, kept into the distance.
 float tuss=texture(macro,wp.xz*.33+mv3*.2).r;
 meadow*=mix(1.,mix(.62,1.34,smoothstep(.3,.7,tuss)),.55+.45*far);
 vec3 gravel=mix(texture(gravel_a,wp.xz*.2).rgb,texture(gravel_a,uv2*1.7).rgb,far);
 vec3 mud=mix(texture(mud_a,wp.xz*.33).rgb,texture(mud_a,uv2*2.1).rgb,far);
 vec3 snow=texture(snow_a,wp.xz*.07).rgb;
 vec3 tri=abs(n);
 float bx=tri.x/(tri.x+tri.z+.0001);
 // Bent bedding, so strata never read as terraces.
 vec2 bend=vec2(0.,(mv-.5)*7.+(mv2-.5)*2.);
 vec2 ra=wp.xy+bend,rb=wp.zy+bend;
 float coarse=mix(.3,.75,smoothstep(50.,420.,dist));
 vec3 rock=mix(mix(texture(rock_a,ra*.09).rgb,texture(rock_a,rb*.09).rgb,bx),mix(texture(rock_a,ra*GRAIN+.37).rgb,texture(rock_a,rb*GRAIN+.37).rgb,bx),coarse);
 // Dark seepage streaks and pale weathered faces.
 rock*=mix(1.,mix(.66,1.12,smoothstep(.3,.7,texture(macro,vec2((wp.x+wp.z)*.021,wp.y*.0035)).r)),smoothstep(.4,.65,mv2))*mix(vec3(.9,.94,1.02),vec3(1.1,1.03,.94),mv2);
 // Fractured faces at 9 m and 2.5 m: joints the height grid cannot carry, shaded underneath.
 vec2 fz=nxy(macro_n,ra*.013)+nxy(macro_n,ra*.047+.4)*.7,fx=nxy(macro_n,rb*.013)+nxy(macro_n,rb*.047+.4)*.7;
 vec3 crack=mix(vec3(fz.x,fz.y,0.),vec3(0.,fx.y,fx.x),bx);
 rock*=1.-.4*clamp(-crack.y*1.3,0.,1.);
 // Bedding: warm and cool strata bands that wander gently, strongest on steep faces.
 // Beds dip a few degrees and warp over hundreds of metres; ledges and their snow use the same planes.
 float bed=dot(wp,vec3(.021,.11,.013))+mv*2.2+(mv2-.5)*.7;
 float band=smoothstep(.2,.8,abs(fract(bed)-.5)*2.);
 float band2=step(.82,fract(bed*.37+.13));
 rock*=mix(vec3(1.),mix(vec3(1.08,1.02,.93),vec3(.8,.82,.86),band)*mix(1.,.7,band2),smoothstep(.3,.6,mv3*.5+mv*.5));
 // Joints: near rock breaks into blocks along its beds, each a little off its neighbour in tone and tilt.
 // Beds run from three to over ten metres thick, joints lean, and half of them never opened, so it is never masonry.
 vec2 jp=vec2((bx>.5?wp.z:wp.x)*.15,bed*1.9+.7*sin(bed*2.3)+mv2*2.)+(bx>.5?fx:fz)*.2;
 float row=floor(jp.y);
 jp.x=jp.x*(.35+.9*hash(vec2(row,3.)))+hash(vec2(row,9.))*7.+(fract(jp.y)-.5)*(hash(vec2(row,5.))-.5)*1.8;
 vec2 cell=vec2(floor(jp.x),row),in_cell=fract(jp)*vec2(7.,4.);
 float gap=min(in_cell.x+9.*step(.5,hash(cell+53.)),in_cell.y+9.*step(.55,hash(cell+71.)));
 vec2 block=vec2(hash(cell),hash(cell+31.))-.5;
 float broken=(1.-smoothstep(110.,340.,dist))*mix(.35,1.,smoothstep(.35,.6,mv2));
 // On the easier slopes the face lies as broken stone rather than clean beds.
 rock=mix(rock,gravel*1.1,broken*smoothstep(.45,.75,n.y)*smoothstep(-.35,.25,block.x+mv3-.5)*.7);
 rock*=1.+broken*(block.x*.32-.5*(1.-smoothstep(.05,.3+dist*.004,gap)));
 vec3 sand=vec3(1.5,.92,.6);
 rock=mix(rock,vec3(dot(rock,vec3(.36)))*vec3(.93,.97,1.05),smoothstep(300.,420.,wp.y)*(1.-canyon)*.8); // cold grey up high, as rock.gdshader
 rock=mix(rock,dot(rock,vec3(.4))*sand,canyon*.85);
 gravel=mix(gravel,dot(gravel,vec3(.36))*sand,canyon*.7);
 // Relief the mesh is too coarse to carry: hides far facets and shapes snow drifts.
 vec2 big=nxy(macro_n,wp.xz*.0037)+nxy(macro_n,wp.xz*.0131+.3)*.6;
 float wet=COLOR.b;
 float slope=1.-n.y;
 float lum=dot(meadow,vec3(.33));
 float wf=smoothstep(.35,.65,COLOR.r+(mv2-.5)*.5);
 float wm=smoothstep(.35,.65,COLOR.g+(mv2-.5)*.55+(lum-.3)*.4);
 // Leaf litter gives way to bare soil in patches; meadow dries out on the crowns.
 vec3 alb=mix(gravel,forest*mix(vec3(.8,.84,.78),vec3(1.12,1.05,.92),mv3),wf);
 alb=mix(alb,meadow*mix(vec3(1.14,1.02,.7),vec3(.84,1.04,.88),mv)*mix(.7,1.16,mv3)*mix(vec3(1.),vec3(1.42,1.08,.8),smoothstep(.45,.75,mv2)),wm); // dry grass on the rises
 // Worn earth shows through where the sward is thin: hoof paths and rabbit scrapes.
 alb=mix(alb,mud*vec3(1.5,1.32,1.05),wm*smoothstep(.60,.74,mv3*.7+tuss*.3)*smoothstep(.62,.42,mv2)*.8);
 float wmud=smoothstep(.25,.75,wet+(mv3-.5)*.5);
 alb=mix(alb,mud*vec3(.8,.76,.7),wmud*.9);
 float wr=smoothstep(.2,.4,slope+(mv2-.5)*.14+(mv3-.5)*.06+max(-gully,0.));
 alb=mix(alb,rock,wr);
 // Scree aprons where the rock faces ease into the slopes below them.
 float scree=smoothstep(.1,.19,slope+(mv3-.5)*.08)*(1.-wr)*smoothstep(.4,.62,mv2+.15*smoothstep(250.,420.,wp.y));
 alb=mix(alb,gravel*mix(vec3(.85),vec3(1.1),mv3),scree*.85);
 // Snow. How much has fallen and stayed: height, aspect, drifting into couloirs.
 float tilt=length(n.xz)/max(n.y,.05);
 float shade=-dot(n.xz,normalize(sun_dir.xz+1e-4));
 float fall=clamp(COLOR.a*1.4+(wp.y-snowline)/70.+.5+shade*.5+gully*.55+(mv2-.5)*.5,0.,1.);
 // What a slope can hold: all of it up to 35 degrees, only ledges past 50, bare rock past 60.
 float hold=1.-smoothstep(.62,1.55,tilt-gully*(gully<0.?1.2:.3)-shade*.18+(mv2-.5)*.35);
 float cover=fall*hold;
 // Order in which ground goes white: the treads of the beds first, then joints and hollows, the outer faces last.
 float strike=texture(macro,vec2((wp.x-wp.z)*.006,floor(bed)*.37)).r;
 float ledge=fract(bed)*.2+fract(bed*3.7+strike)*.22+strike*.2+mv3*.38;
 float relief=mix(mix(mv3,mv2,.4),ledge,smoothstep(.3,.7,tilt));
 relief=mix(relief,dot(rock,vec3(.6)),.2);
 float soft=(distant?.24:.09)+fwidth(relief)*.8;
 float ws=smoothstep(relief-soft,relief+soft,cover*(1.+2.*soft)-soft*.5+smoothstep(.75,1.,cover)*.4);
 alb*=mix(vec3(.74,.8,.72),vec3(1.2,1.12,1.02),mv);
 alb=mix(alb,snow*mix(vec3(.8,.87,.98),vec3(1.),smoothstep(-.5,.5,big.x*sun_dir.x+big.y*sun_dir.z+(mv2-.5))),ws);
 float sk=soak(wp)*(1.-ws);
 // Spray freezes on the high falls' margins: runs of verglas hanging down the rock, clear of the running water.
 float ice=sk*smoothstep(345.,375.,wp.y)*(1.-canyon)*smoothstep(.3,.8,tilt);
 ice=smoothstep(.62,.8,texture(macro,vec2((wp.x+wp.z)*.06,wp.y*.006)).r*.6+texture(macro,vec2((wp.x+wp.z)*.23,wp.y*.017)).r*.3+ice*.4)*smoothstep(0.,.25,ice);
 alb=mix(alb,vec3(.66,.79,.88),ice*.9);
 sk*=1.-ice;
 ALBEDO=alb*mix(1.,.5,wet*(1.-ws))*mix(1.,.42,sk);
 if(distant){
  // Forest seen from kilometres off: a dark nap in belts, ragged at the treeline.
  float wood=smoothstep(.42,.56,mv2*.55+mv*.45+(COLOR.r-.3)*.25)*(1.-smoothstep(330.,430.,wp.y+(mv3-.5)*110.))*(1.-smoothstep(.55,1.,tilt))*(1.-wet)*(1.-canyon*.6);
  ALBEDO=mix(ALBEDO,vec3(.045,.07,.035)*(.6+.9*mv3),wood*(1.-ws)*.9);
 }
 snowy=ws;
 float near=1.-smoothstep(40.,220.,dist);
 vec3 nw=n+vec3(big.x,0.,big.y)*(.1+.3*far+.32*ws);
 // Fine relief has zero weight beyond 220 m. Use explicit gradients
 // inside divergent branches to preserve mip selection at the boundary.
 vec2 dx=dFdx(wp.xz),dy=dFdy(wp.xz);
 if(near>0. && wr<1.){
  vec2 pn=mix(textureGrad(gravel_n,wp.xz*.2,dx*.2,dy*.2).xy,textureGrad(forest_n,uv,dx*.25,dy*.25).xy,wf);
  pn=mix(pn,textureGrad(meadow_n,uv,dx*.25,dy*.25).xy,wm);
  if(wmud>0.) pn=mix(pn,textureGrad(mud_n,wp.xz*.33,dx*.33,dy*.33).xy,wmud*.9);
  pn=pn*2.-1.;
  if(ws>0.) pn=mix(pn,(textureGrad(snow_n,wp.xz*.07,dx*.07,dy*.07).xy*2.-1.)*.35,ws);
  nw+=vec3(pn.x,0.,pn.y)*.75*near*(1.-wr);
 }
 vec2 da=dFdx(ra),ea=dFdy(ra),db=dFdx(rb),eb=dFdy(rb);
 if(wr>0.){
  vec2 rz=textureGrad(rock_n,ra*.09,da*.09,ea*.09).xy+.8*textureGrad(rock_n,ra*GRAIN+.37,da*GRAIN,ea*GRAIN).xy;
  vec2 rx=textureGrad(rock_n,rb*.09,db*.09,eb*.09).xy+.8*textureGrad(rock_n,rb*GRAIN+.37,db*GRAIN,eb*GRAIN).xy;
  rz=rz*2.-1.8;
  rx=rx*2.-1.8;
  nw+=mix(vec3(rz.x,rz.y,0.),vec3(0.,rx.y,rx.x),bx)*.75*wr*(.25+.75*near);
  nw+=(crack*.8+mix(vec3(block.x,block.y+.1,0.),vec3(0.,block.y+.1,block.x),step(.5,bx))*broken)*wr*(1.-.6*ws);
 }
 NORMAL=normalize((VIEW_MATRIX*vec4(normalize(nw),0.)).xyz);
 ROUGHNESS=mix(mix(mix(.93,.82,wr),.5,ws),.28,ice)*mix(1.,.3,wmud*(1.-ws))*mix(1.,.35,sk);
 SPECULAR=.3+.25*ws;
 // Ice crystals catch the sun close to the camera.
 float glint=step(.992,hash(floor(wp.xz*11.)+floor(dot(VIEW,vec3(31.,17.,23.)))));
 EMISSION=vec3(glint*ws*(1.-smoothstep(6.,38.,dist))*max(dot(n,sun_dir),0.)*1.6);
}
void light(){
 float nl=max(dot(NORMAL,LIGHT),0.);
 DIFFUSE_LIGHT+=nl*ATTENUATION*LIGHT_COLOR/PI;
 float gloss=1.-ROUGHNESS;
 float p=exp2(1.+gloss*9.);
 SPECULAR_LIGHT+=pow(max(dot(NORMAL,normalize(LIGHT+VIEW)),0.),p)*(p+8.)*.004*gloss*nl*ATTENUATION*LIGHT_COLOR;
 // Snow out of the sun is lit by the sky alone: blue shadows.
 if(LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT+=snowy*(1.-nl*ATTENUATION)*vec3(.03,.09,.23)*length(LIGHT_COLOR)/PI;
}
