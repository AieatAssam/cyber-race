#include "res://coverage.gdshaderinc"
#ifdef DITHERED
#include "res://lod.gdshaderinc"
#endif
// Skyline towers by night: floors are lit by tenant, and each window opens on a room with a lamp-lined ceiling.
// Everything is measured in metres, so a stretched tower gets more floors, not taller ones.
varying vec3 at; // metres along the wall, height, tower seed
varying vec3 wp;
varying vec3 wn;
varying flat vec4 plan; // use, cladding, extra lights, coating: one draw per tower
float hash(vec2 p){ vec3 q=fract(p.xyx*.1031); q+=dot(q,q.yzx+33.33); return fract((q.x+q.y)*q.z); }
vec3 hash3(vec2 p){ vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973)); q+=dot(q,q.yxz+33.33); return fract((q.xxy+q.yzz)*q.zyx); }
void vertex(){
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
 at=vec3(dot(wp.xz,normalize(vec2(wn.z,-wn.x)+.0001)),wp.y,INSTANCE_CUSTOM.z);
 float seed=INSTANCE_CUSTOM.z;
 plan=vec4(hash(vec2(seed*91.,3.)),fract(seed*7.3),hash(vec2(seed*53.,8.)),fract(seed*3.7));
}
void fragment(){
#ifdef DITHERED
 if(lod_hidden(FRAGCOORD.xy,CAMERA_POSITION_WORLD))discard;
#endif
 float seed=at.z;
 float use=plan.x,tone=plan.y,show=plan.z;
 bool flats=use>.72, sheer=use>.44 && !flats; // else offices behind ribbon glazing
 vec2 bay=vec2(flats?3.1:(sheer?1.5:1.8),flats?3.05:3.6+.5*fract(seed*17.));
 vec2 g=at.xy/bay,id=floor(g),uv=fract(g);
 vec2 fp=vec2(fwidth(at.x),fwidth(at.y))/bay;
 float sill=flats?.30:(sheer?.07:.31), head=flats?.86:(sheer?.95:.89), jamb=flats?.13:(sheer?.022:.045);
 // Metres the view slides along the wall for each metre it goes in.
 vec3 ray=normalize(wp-CAMERA_POSITION_WORLD);
 vec3 side=normalize(vec3(wn.z,0.,-wn.x)+vec3(1e-5));
 vec2 slip=clamp(vec2(dot(ray,side),ray.y)/max(-dot(ray,wn),.12),-4.,4.);
 vec2 in_uv=g+slip*(flats?.55:.24)/bay;
 float hole=band(g.y-sill,head-sill)*band(g.x-jamb,1.-2.*jamb);
 float pane=hole*band(in_uv.y-sill,head-sill)*band(in_uv.x-jamb,1.-2.*jamb);
 pane=mix(pane,hole,smoothstep(.25,.6,max(fp.x,fp.y)));
 vec3 dice=hash3(id+seed*9.); // this window's own numbers
 // Who is in: whole stretches of floors stand empty, tenants take runs of bays, flats go room by room.
 float zone=hash(vec2(floor(id.y/7.+seed*5.),seed*37.));
 float run=flats?1.:4.+floor(7.*hash(vec2(id.y,seed*13.)));
 float tenant=hash(vec2(floor(g.x/run+seed*3.),id.y)+seed*61.);
 float share=flats?.36:mix(.16,.68,zone);
 float on=step(tenant,share)*(flats?1.:step(.10,dice.x));
 float own=mix(.55+.75*dice.y,.92,smoothstep(.35,.9,fp.x));
 on=mix(on,share*.92,smoothstep(.5,1.3,max(fp.x/run,fp.y)));
 float mood=fract(tenant*47.+zone*3.);
 vec3 lamp=flats?mix(vec3(1.,.60,.27),vec3(1.,.80,.55),mood):(mood<.55?vec3(.86,.94,1.):(mood<.85?vec3(1.,.90,.72):vec3(1.,.70,.38)));
 if(flats && mood>.93)lamp=vec3(.42,.62,1.);
 float room=.40;
 if(fp.y<.22){
  // From below you look up at the ceiling and its rows of fittings, from above down at the floor.
  float up=max(head+.03-uv.y,0.)*bay.y/max(slip.y,.001),down=(uv.y+.02)*bay.y/max(-slip.y,.001);
  float deep=min(min(up,down),flats?4.:9.);
  float ceiling=step(up,flats?4.:9.),ground=step(down,flats?4.:9.);
  room=.30+.16*hash(floor(vec2(g.x*2.+slip.x*deep,uv.y*3.)));
  room=mix(room,.62*exp(-deep*.07)+(flats?0.:2.1)*band(deep/2.4,.16),ceiling);
  room=mix(room,.15,ground*(1.-ceiling));
  float blind=dice.z;
  room=mix(room,.44,step(blind,.24)*edge_aa(head-blind*2.2,uv.y));
  room=mix(room,.40,smoothstep(.08,.22,fp.y));
 }
 vec3 light=lamp*on*own*room*pane*1.6;
 // Wall: spandrel, pier and slab edge in one of five claddings, streaked under the sills.
 vec3 skin=tone<.26?vec3(.085,.066,.052):(tone<.5?vec3(.060,.073,.095):(tone<.72?vec3(.20,.21,.23):(tone<.88?vec3(.30,.275,.24):vec3(.18,.095,.072))));
 float solid=1.-hole;
 float slab=band(g.y+.02,.05);
 float detail=1.-smoothstep(.12,.4,fp.y);
 skin*=mix(1.,.62+.5*hash(vec2(id.x,floor(id.y*.2))),.5*detail)*(1.+.5*slab)*(.82+.25*uv.y*detail);
 float reveal=(hole-pane)*step(fp.y,.6);
 float tilt=(1.-smoothstep(.15,.5,fp.x));
 vec2 lean=vec2(0.);
 if(tilt>0.) lean=(fract(dice.xy*57.)-.5)*(sheer?.050:.034)*tilt;
 // Coated glass mirrors the dusk; every pane sits a little out of true, so the reflection breaks from bay to bay.
 vec3 coat=mix(vec3(.17,.22,.27),vec3(.25,.24,.21),step(.6,plan.w))*(.86+.28*fract(dice.z*31.));
 ALBEDO=mix(mix(skin,coat,pane),skin*.35,reveal);
 METALLIC=mix(.10,.92,pane);
 ROUGHNESS=mix(.58,.11+.12*smoothstep(.2,.8,fp.y),pane);
 SPECULAR=.45;
 NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*(side*lean.x+vec3(0.,lean.y,0.))*pane);
 // A few towers carry floor-edge light lines with a slow colour wash, and one in six a lit pier.
 float wash=.5+.5*sin(at.y*.021+at.x*.012+TIME*.22+seed*40.);
 vec3 neon=mix(vec3(.05,.55,.85),vec3(.85,.12,.42),smoothstep(.2,.8,wash));
 if(show<.10)light+=neon*band(g.y+.04,.07)*(.35+.65*wash)*1.5;
 else if(show>.84)light+=mix(vec3(.10,.62,.85),vec3(1.,.55,.20),step(.92,show))*band(at.x/14.4+.5,.017)*1.7;
 EMISSION=light;
}
