shader_type spatial;
render_mode cull_disabled;
// Spectators from tools/city_kit.py, posed here so one mesh gives any stance.
// INSTANCE_CUSTOM: two random numbers, step light (0 ice .. 1 pink), pose + a random fraction.
// Poses: 0 arms down, 1 both up, 2 one fist or light stick up, 3 clapping, 4 filming, 5 folded, 6 umbrella hand, 7 pointing, 8 hands on lap, 9 not a person.
#include "res://coverage.gdshaderinc"
varying vec3 local;
varying vec4 id;
varying vec2 tag; // part, arm coordinate
varying vec3 ahead;
varying vec3 above;
mat3 rx(float a){ float c=cos(a),s=sin(a); return mat3(vec3(1.,0.,0.),vec3(0.,c,s),vec3(0.,-s,c)); }
mat3 ry(float a){ float c=cos(a),s=sin(a); return mat3(vec3(c,0.,-s),vec3(0.,1.,0.),vec3(s,0.,c)); }
mat3 rz(float a){ float c=cos(a),s=sin(a); return mat3(vec3(c,s,0.),vec3(-s,c,0.),vec3(0.,0.,1.)); }
void vertex(){
 id=INSTANCE_CUSTOM;
 local=VERTEX;
 float pose=floor(id.w), q=fract(id.w);
 float s=sign(UV2.x), a=abs(UV2.x)-1.;
 tag=vec2(UV.x,abs(UV2.x)>.01?a:-1.);
 float d=distance(MODEL_MATRIX[3].xyz,CAMERA_POSITION_WORLD);
 float t=TIME*(5.4+2.6*id.x)+q*40.;
 if(pose<8.5){
  if(abs(UV2.x)>.01){
   float lead=s; // the right arm does the work
   vec4 arm=vec4(.06+.16*id.y,.07,.1,.22+.3*id.x); // forward, outward, inward twist, elbow
   if(pose==1.) arm=vec4(2.7-.5*id.x*step(0.,s)+.22*sin(t+s),-.22-.2*id.y,-.1,.25+.9*fract(id.y*7.+s*.31)+.3*sin(t+s*.7));
   else if(pose==2.) arm=lead>0.?vec4(2.75+.25*sin(t),-.12+.22*sin(t*.5),0.,.28+.3*sin(t+1.)):vec4(.25,.1,.45,1.1);
   else if(pose==3.) arm=vec4(.75+.35*id.x,.06,.40+.22*sin(t*2.1),1.45);
   else if(pose==4.) arm=vec4(1.0+.25*id.x,.04,lead>0.?.30:.42,1.25-.25*id.y);
   else if(pose==5.) arm=vec4(.42,.05,1.12,1.72+.12*s);
   else if(pose==6.) arm=lead>0.?vec4(.35,.0,.05,1.9):vec4(.1,.06,.1,.3);
   else if(pose==7.) arm=lead>0.?vec4(1.2+.1*sin(t*.3),.12-.3*id.y,0.,.5+.4*id.x):vec4(.1,.06,.1,.4);
   else if(pose==8.) arm=vec4(.42+.1*id.x,.05,.22,.85);
   vec3 root=vec3(s*.172,1.385,0.);
   vec3 p=VERTEX-root,n=NORMAL;
   if(UV.x>4.5){
    // The phone: held when filming, drawn out into a light stick for some raised fists, gone otherwise.
    float stick=pose==2. && id.y>.42?1.:0.;
    if(stick>.5){ p.y=-.62+(p.y+.66)*2.6; p.z*=.34; }
    else if(pose!=4.) p=vec3(0.,.02,0.);
    a=2.;
   }
   mat3 fore=rx(-arm.w*smoothstep(.78,1.22,a));
   p=fore*(p+vec3(0.,.29,0.))-vec3(0.,.29,0.);
   float k=smoothstep(-.12,.16,a);
   mat3 upper=rz(s*arm.y*k)*rx(-arm.x*k)*ry(-s*arm.z*k);
   VERTEX=root+upper*p+vec3(0.,.035*smoothstep(1.,2.4,arm.x)*k,0.);
   NORMAL=upper*(fore*n);
  }
  if(UV.y>.5){
   // Heads follow the cars, each in its own time.
   mat3 look=ry((id.x-.5)*1.1+.35*sin(TIME*.7+q*30.))*rx(.16*(id.y-.35)+(pose==4.?-.05:0.));
   vec3 neck=vec3(0.,1.48,0.);
   VERTEX=neck+look*(VERTEX-neck);
   NORMAL=look*NORMAL;
  }
  float loose=smoothstep(.5,1.6,VERTEX.y);
  VERTEX.x+=loose*(.05*sin(TIME*1.3+q*50.)+.07*(id.y-.5));
  VERTEX.z+=loose*.10*(id.x-.6);
  if(pose==1. || pose==2.) VERTEX.y+=.09*pow(max(0.,sin(t)),2.)*(1.-smoothstep(40.,100.,d));
 }
 ahead=normalize(mat3(MODELVIEW_MATRIX)*vec3(0.,0.,1.));
 above=normalize(mat3(VIEW_MATRIX)*vec3(0.,1.,0.));
}
float spot(vec2 p,vec2 at,vec2 r){ return 1.-smoothstep(.55,1.15,length((p-at)/r)); }
float pick(float v){ return fract(sin(v*91.7)*4373.5); }
void fragment(){
 float part=floor(tag.x+.5), arm=tag.y, pose=floor(id.w);
 float h1=pick(id.x+.13),h2=pick(id.y+.71),h3=pick(id.x*3.1+id.y);
 vec3 skin=h1<.62?mix(vec3(.60,.37,.25),vec3(.74,.50,.36),h2):(h1<.84?vec3(.38,.21,.125):vec3(.17,.085,.05));
 vec3 hair=h2<.70?vec3(.016,.013,.012)*(1.+h3):(h2<.84?vec3(.085,.043,.022):(h2<.93?vec3(.22,.15,.075):(h3<.5?vec3(.42,.05,.20):vec3(.04,.26,.32))));
 // Real crowds wear black, navy, grey and white; one in six shows a colour, dulled by the night.
 vec3 top=h3<.28?vec3(.020,.021,.025):(h3<.38?vec3(.030,.045,.095):(h3<.50?vec3(.15,.155,.165):(h3<.58?vec3(.36,.355,.345):(h3<.70?vec3(.21,.155,.09):(h3<.82?vec3(.055,.065,.045):(h3<.88?vec3(.20,.024,.022):(h3<.92?vec3(.30,.17,.03):(h3<.97?vec3(.022,.095,.15):vec3(.22,.04,.11)))))))));
 vec3 under=h2<.45?vec3(.56,.55,.53):(h2<.7?vec3(.035,.036,.04):vec3(.32,.07,.06));
 vec3 legs=h1<.45?vec3(.030,.043,.078):(h1<.72?vec3(.018,.018,.021):(h1<.88?vec3(.17,.135,.09):vec3(.13,.135,.14)));
 bool tee=h2>.62 && h3>.38;
 float shade=1.,gloss=.78;
 vec3 glow=vec3(0.);
 vec2 f=local.xy;
 if(part<.5){
  ALBEDO=top;
  if(pose<8.5){
   if(tee && arm>.62) ALBEDO=mix(top,skin,edge_aa(.62,arm));
   if(!tee && arm<-.5 && local.z>0.){
    // Open front over a shirt, or a zip.
    float open=(.018+.055*smoothstep(1.40,.95,f.y))*step(.35,h1);
    ALBEDO=mix(ALBEDO,h1<.35?top*.4:under,edge_aa(abs(f.x),max(open,.006)));
   }
   if(tee && h1>.66 && arm<-.5) ALBEDO=mix(ALBEDO,under,band(f.y*11.,.42)*step(f.y,1.34));
   if(h2<.17 && f.y>1.405 && arm<-.5) ALBEDO=mix(vec3(.02,.36,.48),vec3(.52,.04,.20),band(f.y*24.,.5)); // team scarf
   // Folds gather at the waist and elbows.
   float near=1.-smoothstep(8.,34.,length(VERTEX));
   float a=atan(local.z,local.x);
   float run=sin(a*4.+f.y*23.+id.x*40.+2.*sin(f.y*12.+a*2.));
   ALBEDO*=1.+.22*run*near;
   NORMAL=normalize(NORMAL+vec3(run*.16,.10*sin(f.y*37.+a*3.),0.)*near);
   shade=arm>-.5?1.:mix(.55,1.,smoothstep(.205,.10,abs(f.x)-.0))*mix(.75,1.,smoothstep(.84,1.02,f.y));
  }else{ ALBEDO=h1<.4?vec3(.55,.60,.64):top; gloss=.35; }
 }else if(part<1.5){
  ALBEDO=skin;
  if(arm<-.5 && local.z>.03){
   // Painted features: seen from the track they are what makes a head a face.
   float x=abs(f.x);
   float shout=pose==1. || (pose==2. && id.x>.5)?1.:0.;
   ALBEDO*=1.+.10*spot(vec2(x,f.y),vec2(.040,1.600),vec2(.022,.016));
   ALBEDO=mix(ALBEDO,skin*.42,spot(vec2(x,f.y),vec2(.031,1.637),vec2(.021,.013))*.8);
   ALBEDO=mix(ALBEDO,vec3(.015),spot(vec2(x,f.y),vec2(.031,1.634),vec2(.0125,.0062)));
   ALBEDO=mix(ALBEDO,hair,spot(vec2(x,f.y),vec2(.031,1.6565),vec2(.0185,.0048))*.9);
   ALBEDO=mix(ALBEDO,skin*.5,spot(f,vec2(0.,1.597),vec2(.015,.006))*.75);
   ALBEDO=mix(ALBEDO,skin*vec3(.62,.34,.34),spot(f,vec2(0.,1.571),vec2(.025,.0075+.010*shout)));
   ALBEDO=mix(ALBEDO,vec3(.03,.012,.012),spot(f,vec2(0.,1.571),vec2(.018,.0022+.011*shout)));
   shade=mix(.42,1.,smoothstep(1.525,1.553,f.y)); // under the jaw
   if(pose==4.) glow=skin*vec3(.35,.5,.62)*.5*smoothstep(1.50,1.62,f.y);
  }
  gloss=.55;
 }else if(part<2.5){ ALBEDO=legs; shade=mix(.45,.9,smoothstep(.1,.95,f.y)); }
 else if(part<3.5){ ALBEDO=hair*(1.+.6*sin(atan(local.z,local.x)*34.+f.y*20.)*(1.-smoothstep(5.,18.,length(VERTEX)))); gloss=.42; }
 else if(part<4.5){ ALBEDO=h3<.4?vec3(.42):vec3(.02); shade=.45; }
 else{ ALBEDO=vec3(.01); if(pose==2.) glow=(id.x<.5?vec3(.10,1.25,1.7):vec3(1.8,.16,.72))*1.3; else glow=local.x<.16?vec3(0.):vec3(.2,.32,.42); }
 // Light: the track floods from ahead and above, a lit step nosing behind each row, and neighbours blocking the lower body.
 float key=clamp(dot(NORMAL,normalize(ahead*.8+above*.62))*.75+.25,0.,1.);
 float crowd=mix(.30,1.,smoothstep(.35,1.35,f.y));
 vec3 strip=mix(vec3(.10,.62,.78),vec3(.85,.16,.42),id.z);
 float rim=pow(1.-max(dot(NORMAL,VIEW),0.),2.6)*clamp(.35-dot(NORMAL,ahead)*.7,0.,1.);
 AO=shade*crowd;
 AO_LIGHT_AFFECT=.6;
 EMISSION=glow+(ALBEDO*(key*key*vec3(.62,.58,.52)+vec3(.045,.05,.065)+strip*.20*max(-dot(NORMAL,above),0.))*crowd+strip*rim*.34)*shade;
 ROUGHNESS=gloss;
 SPECULAR=.35;
}
