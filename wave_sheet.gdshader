shader_type spatial;
render_mode cull_disabled,depth_draw_never,specular_schlick_ggx;
// A storm wave breaking over the sea wall. The mesh is a flat grid (UV.x along the road,
// UV.y from the sea to the lip); the shape is made here from `p` (0..1 over the strike):
// the sheet rears up over the seaward parapet, curls across the deck and collapses.
// Shaded (ambient and lightning light it), translucent green-white water with streaks
// running up the face, a torn foam lip and a body that thins to spray as it falls.
uniform float p=0.;
uniform float flash=0.;
varying float lip;
varying float body;
varying vec3 wpos;
float h21(vec2 q){return fract(sin(dot(q,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 q){vec2 i=floor(q),f=fract(q);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
void vertex(){
 float u=UV.x, v=UV.y;
 float rise=smoothstep(0.,.4,p), fall=smoothstep(.45,1.,p);
 float ends=sin(3.14159*u);
 float ragged=.75+.5*vn(vec2(u*9.,p*3.));
 float reach=24.*rise*ragged*ends;
 float h=(13.+3.*vn(vec2(u*5.,1.)))*ends;
 // Up the seaward face, then over the parapet toward the landward side.
 float a=v*3.*rise;
 float up=min(a,1.57);
 float over=max(a-1.57,0.)/1.43;
 vec3 pos=vec3(16.-2.*(1.-cos(up))-over*reach,-4.+h*sin(up)*rise-over*h*.45,(u-.5)*60.);
 pos.y-=fall*fall*(8.+14.*v);
 pos.x-=fall*6.*v;
 VERTEX=pos;
 wpos=(MODEL_MATRIX*vec4(pos,1.)).xyz;
 lip=smoothstep(.45,.9,v);
 body=ends;
}
void fragment(){
 // Water sheeting up the face: thin vertical streaks running toward the lip.
 vec2 q=vec2(UV.x*90.,UV.y*5.-p*9.);
 float streak=vn(vec2(q.x,q.y*.25))*.55+vn(vec2(q.x*.4,q.y*1.5))*.45;
 streak=smoothstep(.25,.85,streak);
 float fall=smoothstep(.45,1.,p);
 // Tear into tendrils toward the lip and as it falls.
 float tear=smoothstep(.4,.6,vn(vec2(UV.x*34.,UV.y*4.+p*4.))*.7+vn(vec2(UV.x*90.,UV.y*9.))*.3+.62-UV.y*.55-fall*.6);
 float a=tear*body*(1.-smoothstep(.8,1.,p))*smoothstep(0.,.08,p);
 // Green-black water in the face, white only where it tears: lip, streaks, the fall.
 vec3 water=mix(vec3(.04,.12,.12),vec3(.2,.38,.38),streak);
 vec3 foam=vec3(.85,.9,.92);
 float white=clamp(lip*smoothstep(.2,.6,streak+.3)+fall*.5*streak+smoothstep(.6,.9,streak)*.6,0.,1.);
 ALBEDO=mix(water,foam,white);
 // Thin out right in front of the lens: the car punches through, the screen never washes.
 float near=smoothstep(5.,18.,length(wpos-CAMERA_POSITION_WORLD));
 ALPHA=clamp(a*(.45+.25*streak+.4*white),0.,.92)*near;
 ROUGHNESS=.25;
 SPECULAR=.6;
 EMISSION=vec3(.5,.62,.8)*flash*.6*ALPHA;
}
