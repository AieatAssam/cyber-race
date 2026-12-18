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
 // Solid body; only the crest tears, and as it falls the sheet breaks into vertical curtains.
 float n1=vn(vec2(UV.x*34.,UV.y*4.+p*4.))*.7+vn(vec2(UV.x*90.,UV.y*9.))*.3;
 float crest_tear=1.-smoothstep(.82,1.,UV.y)*smoothstep(.45,.7,n1);
 float curtains=mix(1.,smoothstep(.35,.55,vn(vec2(UV.x*70.,UV.y*1.5+p*6.))),fall);
 float a=crest_tear*curtains*body*(1.-smoothstep(.82,1.,p))*smoothstep(0.,.06,p);
 // Heavy dark-green water in the face, a thick churning white crest.
 vec3 water=mix(vec3(.01,.07,.06),vec3(.05,.2,.16),streak);
 vec3 foam=vec3(.88,.92,.93);
 float crest=smoothstep(.55,.75,UV.y+.15*n1);
 float white=clamp(crest*(.75+.25*streak)+fall*.6*streak+smoothstep(.7,.95,streak)*.3,0.,1.);
 ALBEDO=mix(water,foam,white);
 float near=smoothstep(4.,14.,length(wpos-CAMERA_POSITION_WORLD));
 ALPHA=clamp(a*mix(.93,1.,white),0.,1.)*near;
 ROUGHNESS=mix(.12,.6,white);
 SPECULAR=.55;
 EMISSION=vec3(.5,.62,.8)*flash*.5*(.3+white);
}
