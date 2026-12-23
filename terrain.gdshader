shader_type spatial;
// Preserve terrain. COLOR = forest floor, meadow, wetness near water, snow bias.
// UV.x = canyon weight: rock and scree there take the sandstone of the cliff scans. UV.y = depth in a couloir, below 0 on a sharp summit.
// UV2 = on the rock faces of preserve.gd _face(): how deep in a recess, and 1 where the mesh carries the beds itself.
// Slope picks rock (side projection), height and bias pick snow, wet ground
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
varying vec2 face;
void vertex(){wp=VERTEX;wn=NORMAL;gully=UV.y;face=UV2;canyon=UV.x;}
vec2 nxy(sampler2D t,vec2 uv){return texture(t,uv).xy*2.-1.;}
vec2 nxyg(sampler2D t,vec2 uv,vec2 x,vec2 y){return textureGrad(t,uv,x,y).xy*2.-1.;}
float hash(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
// The beds of preserve.gd dip() and bed(): the whole number is the bed, 3 to 20 m thick, the rest the height within it.
float dip(vec2 p){return dot(p,vec2(.05,.035))+4.*sin(dot(p,vec2(.0113,.0071)))+2.*sin(dot(p,vec2(-.017,.023)));}
float bed(float b){return (b+1.6*sin(b*.31)+.4*sin(b*.83+1.))/7.;}
void fragment(){
 vec3 n=normalize(wn), flat_n=normalize(cross(dFdx(wp),dFdy(wp)));
 n=normalize(mix(n,flat_n*sign(dot(flat_n,n)),.6*face.y)); // broken rock is flat faces with edges between
 float dist=length(VERTEX);
 float far=smoothstep(18.,110.,dist);
 float mv=texture(macro,wp.xz*.0019).r;
 float mv2=texture(macro,wp.xz*.0127+.37).r;
 float mv3=texture(macro,wp.xz*.071+.61).r;
 vec3 tri=abs(n);
 float bx=smoothstep(.3,.7,tri.x/(tri.x+tri.z+.0001));
 float slope=1.-n.y;
 float wr=smoothstep(.2,.4,slope+(mv2-.5)*.14+(mv3-.5)*.06+max(-gully,0.));
 wr=mix(wr,1.,.7*face.y); // a ledge holds only a dusting of soil
 vec2 dx=dFdx(wp.xz),dy=dFdy(wp.xz);
 // Side projection that follows the beds: across the face and up through the strata.
 float up=wp.y+dip(wp.xz), at=bed(up), row=floor(at), rise=at-row, member=floor(at*.23+.4);
 vec2 ra=vec2(wp.x,up),rb=vec2(wp.z,up);
 vec2 da=dFdx(ra),ea=dFdy(ra),db=dFdx(rb),eb=dFdy(rb);
 vec3 rock=vec3(.14),crack=vec3(0.),grit=vec3(0.);
 vec2 block=vec2(0.);
 float seep=texture(macro,vec2((wp.x+wp.z)*.021,wp.y*.0035)).r, soft_=max(.06,fwidth(at)*1.5);
 float broken=0.;
 if(wr>0.){
  // Each group of beds starts its scan elsewhere, so the repeat is broken and the break falls on a bedding plane.
  vec2 jump=vec2(hash(vec2(member,2.)),hash(vec2(member,8.)))*vec2(1.,.6);
  // The scan at its true 38 m, times itself at 9 m close to and at 160 m far off: light and dark multiply, so neither blurs the other.
  float k=dist<260.?.11:.0063, amp=dist<260.?1.-smoothstep(120.,260.,dist):smoothstep(260.,620.,dist);
  const float K=.026;
  vec3 r1=mix(textureGrad(rock_a,ra*K+jump,da*K,ea*K).rgb,textureGrad(rock_a,rb*K+jump,db*K,eb*K).rgb,bx);
  vec3 r2=mix(textureGrad(rock_a,ra*k+jump.yx,da*k,ea*k).rgb,textureGrad(rock_a,rb*k+jump.yx,db*k,eb*k).rgb,bx);
  rock=r1*mix(vec3(1.),clamp(r2/.145,.35,2.2),amp*.8);
  vec2 gz=nxyg(rock_n,ra*K+jump,da*K,ea*K),gx=nxyg(rock_n,rb*K+jump,db*K,eb*K);
  vec2 hz=nxyg(rock_n,ra*k+jump.yx,da*k,ea*k),hx=nxyg(rock_n,rb*k+jump.yx,db*k,eb*k);
  gz=gz*1.1+hz*amp;gx=gx*1.1+hx*amp;
  grit=mix(vec3(gz.x,gz.y,0.),vec3(0.,gx.y,gx.x),bx);
  // Flutes and pillars: taller than wide, which the height grid cannot carry, shaded in their recesses.
  vec2 fl=vec2(.021,.0065),fs=vec2(.063,.03);
  vec2 fz=nxyg(macro_n,ra*fl,da*fl,ea*fl)+nxyg(macro_n,ra*fs+.4,da*fs,ea*fs)*.7,fx=nxyg(macro_n,rb*fl,db*fl,eb*fl)+nxyg(macro_n,rb*fs+.4,db*fs,eb*fs)*.7;
  crack=mix(vec3(fz.x,fz.y*.5,0.),vec3(0.,fx.y*.5,fx.x),bx);
  // Dark seepage streaks and pale weathered faces.
  rock*=mix(1.,mix(.62,1.12,smoothstep(.3,.7,seep)),smoothstep(.4,.65,mv2))*mix(vec3(.9,.94,1.02),vec3(1.1,1.03,.94),mv2);
  // Hard beds stand proud and pale, soft ones sit back: shade under every overhang, dust and turf on every ledge.
  float hard=hash(vec2(row,1.)), above=hash(vec2(row+1.,1.)), below=hash(vec2(row-1.,1.));
  float under=max(above-hard,0.)*smoothstep(.62-soft_,1.,rise), shelf=max(below-hard,0.)*smoothstep(.16+soft_,0.,rise);
  rock*=mix(.82,1.12,hard)*mix(.86,1.1,hash(vec2(member,5.)))*(1.-.85*under)*(1.+.45*shelf);
  crack.y+=(shelf*1.5-under*1.2)*(1.-face.y);
  // Joints: near rock breaks into blocks along its beds, each a little off its neighbour in tone and tilt.
  // Joints lean, stop at the beds, and half of them never opened, so it is never masonry.
  broken=(1.-smoothstep(110.,340.,dist))*mix(.35,1.,smoothstep(.35,.6,mv2))*(1.-.7*face.y);
  if(broken>0.){
   float sub=rise*floor(1.+2.9*hash(vec2(row,13.))), course=row*4.+floor(sub);
   float jx=(bx>.5?wp.z:wp.x)*(.1+.2*hash(vec2(course,3.)))+hash(vec2(course,9.))*7.+(fract(sub)-.5)*(hash(vec2(course,5.))-.5)*.7+(bx>.5?fx.y:fz.y)*.15;
   vec2 cell=vec2(floor(jx),course);
   float gap=min(fract(jx)*6.+9.*step(.5,hash(cell+53.)),fract(sub)*3.+9.*step(.5,hash(cell+71.)));
   block=vec2(hash(cell),hash(cell+31.))-.5;
   rock*=1.+broken*(block.x*.34-.5*(1.-smoothstep(.05,.3+dist*.004,gap)));
  }
  rock*=1.-.6*face.x;
  // Cold grey up high, as rock.gdshader. In the canyon each group of beds has its own sandstone: rust, buff, cream.
  float tone=hash(vec2(member,7.));
  vec3 sand=mix(mix(vec3(1.5,.86,.54),vec3(1.45,1.,.68),smoothstep(.2,.6,tone)),vec3(1.5,1.2,.92),smoothstep(.75,.85,tone));
  rock=mix(rock,vec3(dot(rock,vec3(.36)))*vec3(.93,.97,1.05),smoothstep(300.,420.,wp.y)*(1.-canyon)*.8);
  rock=mix(rock,dot(rock,vec3(.4))*sand,canyon*.88);
 }
 // Relief the mesh is too coarse to carry: hides far facets and shapes snow drifts.
 vec2 big=nxy(macro_n,wp.xz*.0037)+nxy(macro_n,wp.xz*.0131+.3)*.6;
 float wet=COLOR.b;
 vec3 alb=rock;
 float wf=0.,wm=0.,wmud=0.;
 vec2 uv=wp.xz*.25;
 if(wr<1.){
  // 4 m tiles underfoot, 26 m tiles in the distance, rotated so the two never line up.
  const mat2 TURN=mat2(vec2(.8,.6),vec2(-.6,.8));
  vec2 uv2=TURN*wp.xz*.038,dx2=TURN*dx*.038,dy2=TURN*dy*.038;
  vec3 forest=mix(textureGrad(forest_a,uv,dx*.25,dy*.25).rgb,textureGrad(forest_a,uv2,dx2,dy2).rgb,far);
  vec3 meadow=mix(textureGrad(meadow_a,uv,dx*.25,dy*.25).rgb,textureGrad(meadow_a,uv2,dx2,dy2).rgb,far*.75);
  // Tussocks: the clumped light and shade of long grass, kept into the distance.
  float tuss=textureGrad(macro,wp.xz*.33+mv3*.2,dx*.33,dy*.33).r;
  meadow*=mix(1.,mix(.62,1.34,smoothstep(.3,.7,tuss)),.55+.45*far);
  vec3 gravel=mix(textureGrad(gravel_a,wp.xz*.2,dx*.2,dy*.2).rgb,textureGrad(gravel_a,uv2*1.7,dx2*1.7,dy2*1.7).rgb,far);
  vec3 mud=mix(textureGrad(mud_a,wp.xz*.33,dx*.33,dy*.33).rgb,textureGrad(mud_a,uv2*2.1,dx2*2.1,dy2*2.1).rgb,far);
  gravel=mix(gravel,dot(gravel,vec3(.36))*vec3(1.4,1.,.72),canyon*.7);
  wf=smoothstep(.35,.65,COLOR.r+(mv2-.5)*.5);
  wm=smoothstep(.35,.65,COLOR.g+(mv2-.5)*.55+(dot(meadow,vec3(.33))-.3)*.4);
  // Leaf litter gives way to bare soil in patches; meadow dries out on the crowns.
  alb=mix(gravel,forest*mix(vec3(.8,.84,.78),vec3(1.12,1.05,.92),mv3),wf);
  alb=mix(alb,meadow*mix(vec3(1.14,1.02,.7),vec3(.84,1.04,.88),mv)*mix(.7,1.16,mv3)*mix(vec3(1.),vec3(1.42,1.08,.8),smoothstep(.45,.75,mv2)),wm); // dry grass on the rises
  // Worn earth shows through where the sward is thin: hoof paths and rabbit scrapes.
  alb=mix(alb,mud*vec3(1.5,1.32,1.05),wm*smoothstep(.60,.74,mv3*.7+tuss*.3)*smoothstep(.62,.42,mv2)*.8);
  wmud=smoothstep(.25,.75,wet+(mv3-.5)*.5);
  alb=mix(alb,mud*vec3(.8,.76,.7),wmud*.9);
  // Scree aprons where the rock faces ease into the slopes below them, running down in chutes.
  float scree=smoothstep(.1,.19,slope+(mv3-.5)*.08)*smoothstep(.4,.62,mv2+.2*smoothstep(250.,420.,wp.y)+.2*canyon);
  alb=mix(alb,gravel*mix(vec3(.85),vec3(1.1),mv3),scree*.85);
  alb=mix(alb,rock,wr);
 }
 // Snow. How much has fallen and stayed: height, aspect, drifting into couloirs.
 float tilt=length(n.xz)/max(n.y,.05);
 float shade=-dot(n.xz,normalize(sun_dir.xz+1e-4));
 float fall=clamp(COLOR.a*1.4+(wp.y-snowline)/70.+.5+shade*.5+gully*.55+(mv2-.5)*.5,0.,1.);
 // What a slope can hold: all of it up to 35 degrees, only ledges past 50, bare rock past 60.
 float hold=1.-smoothstep(.62,1.55,tilt-gully*(gully<0.?1.2:.3)-shade*.18+(mv2-.5)*.35);
 float cover=fall*hold;
 // Order in which ground goes white: the treads of the beds first, then joints and hollows, the outer faces last.
 float strike=texture(macro,vec2((wp.x-wp.z)*.006,row*.37)).r;
 float ledge=rise*.2+fract(at*3.7+strike)*.22+strike*.2+mv3*.38;
 float relief=mix(mix(mv3,mv2,.4),ledge,smoothstep(.3,.7,tilt));
 relief=mix(relief,dot(rock,vec3(.6)),.2);
 float soft=(distant?.24:.09)+fwidth(relief)*.8;
 float ws=smoothstep(relief-soft,relief+soft,cover*(1.+2.*soft)-soft*.5+smoothstep(.75,1.,cover)*.4);
 alb*=mix(vec3(.74,.8,.72),vec3(1.2,1.12,1.02),mv);
 if(ws>0.) alb=mix(alb,textureGrad(snow_a,wp.xz*.07,dx*.07,dy*.07).rgb*mix(vec3(.8,.87,.98),vec3(1.),smoothstep(-.5,.5,big.x*sun_dir.x+big.y*sun_dir.z+(mv2-.5))),ws);
 float sk=soak(wp)*(1.-ws);
 // Spray freezes on the high falls' margins: runs of verglas hanging down the rock, clear of the running water.
 float ice=sk*smoothstep(345.,375.,wp.y)*(1.-canyon)*smoothstep(.3,.8,tilt);
 ice=smoothstep(.60,.95,texture(macro,vec2((wp.x+wp.z)*.06,wp.y*.006)).r*.6+texture(macro,vec2((wp.x+wp.z)*.23,wp.y*.017)).r*.3+ice*.4)*smoothstep(0.,.25,ice);
 alb=mix(alb,vec3(.68,.76,.82),ice*.75);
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
 if(near>0. && wr<1.){
  vec2 pn=mix(textureGrad(gravel_n,wp.xz*.2,dx*.2,dy*.2).xy,textureGrad(forest_n,uv,dx*.25,dy*.25).xy,wf);
  pn=mix(pn,textureGrad(meadow_n,uv,dx*.25,dy*.25).xy,wm);
  if(wmud>0.) pn=mix(pn,textureGrad(mud_n,wp.xz*.33,dx*.33,dy*.33).xy,wmud*.9);
  pn=pn*2.-1.;
  if(ws>0.) pn=mix(pn,(textureGrad(snow_n,wp.xz*.07,dx*.07,dy*.07).xy*2.-1.)*.35,ws);
  nw+=vec3(pn.x,0.,pn.y)*.75*near*(1.-wr);
 }
 nw+=(grit*.8+crack*.8+mix(vec3(block.x,block.y+.1,0.),vec3(0.,block.y+.1,block.x),step(.5,bx))*broken)*wr*(1.-.6*ws);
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
