shader_type spatial;
render_mode blend_mix,unshaded,cull_disabled,depth_draw_never,shadows_disabled,skip_vertex_transform;
// Steam, ice fog and ash as eroded noise sheets: rising billows cut by a threshold so the
// edge is ragged, never a soft blob; soft where it meets geometry and near the lens.
// COLOR (instance or vertex) = tint and density. UV.y 0 at the foot.
uniform sampler2D depth_tex:hint_depth_texture,filter_nearest;
uniform float rise=.25;
uniform float scale=3.;
uniform float density=1.;
uniform float near=9.; // metres from the lens over which a sheet thins away
uniform float soft=0.; // 1: thin ragged edges, kept clear of the sheet's own sides
uniform vec3 lit:source_color=vec3(1.);
uniform vec3 core:source_color=vec3(0.);
uniform bool billboard=false;
uniform bool column=true;
uniform bool moving=false; // puffs that travel: seeded by position, their pattern would jump every frame
varying float seed;
void vertex(){
 seed=moving?fract(float(INSTANCE_ID)*.618):fract(MODEL_MATRIX[3].x*.137+MODEL_MATRIX[3].z*.211);
 if(billboard){
  vec3 o=MODEL_MATRIX[3].xyz;
  vec3 f=normalize(vec3(CAMERA_POSITION_WORLD.x-o.x,0.,CAMERA_POSITION_WORLD.z-o.z));
  vec3 r=normalize(cross(vec3(0.,1.,0.),f));
  float sx=length(MODEL_MATRIX[0].xyz), sy=length(MODEL_MATRIX[1].xyz);
  vec3 w=o+r*VERTEX.x*sx+vec3(0.,1.,0.)*VERTEX.y*sy;
  VERTEX=(VIEW_MATRIX*vec4(w,1.)).xyz;
 }else VERTEX=(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
}
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
void fragment(){
 float t=TIME*rise;
 vec2 p=vec2(UV.x,1.-UV.y)*scale+seed*17.;
 p.x+=(vn(vec2(p.y*.7-t,seed*9.))-.5)*.9;
 float y=1.-UV.y;
 float wdt=.08+.4*y;
 float shape=column?smoothstep(wdt,wdt*.25,abs(UV.x-.5+(vn(vec2(y*3.-t*.5,seed*5.))-.5)*.25*y))*smoothstep(0.,.05,y)*smoothstep(1.,.5,y)
  :smoothstep(.5,.15,abs(UV.x-.5))*smoothstep(.5,.2,abs(UV.y-.5));
 shape*=mix(1.,smoothstep(.5,.34,abs(UV.x-.5)),soft);
 if(shape<=0.) discard;
 float n=vn(p*vec2(1.,.6)-vec2(0.,t))*.5+vn(p*2.3-vec2(.3,t*1.7))*.3+vn(p*5.1-vec2(0.,t*2.6))*.2;
 // Folded noise gives round lobes with creases between, and it cuts the edge.
 float puff=1.-(abs(vn(p*1.4-vec2(0.,t*.8))*2.-1.)*.6+abs(vn(p*3.3-vec2(.2,t*1.4))*2.-1.)*.3+abs(vn(p*7.7)*2.-1.)*.1);
 float a=smoothstep(.34-.16*soft,.78+.34*soft,shape*(.55+.5*n)+.55*(puff-.62))*smoothstep(0.,.12+.35*soft,shape);
 // Relief: compare with the noise a little toward the light, so billows have lit shoulders and dark folds.
 vec2 pl=p+vec2(.16,.22);
 float relief=n-(vn(pl*vec2(1.,.6)-vec2(0.,t))*.5+vn(pl*2.3-vec2(.3,t*1.7))*.3+.1);
 float shade=clamp(.3+relief*2.+.55*puff,.15,1.3);
 float d=texture(depth_tex,SCREEN_UV).r;
 vec4 v=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,d,1.); v.xyz/=v.w;
 a*=clamp((VERTEX.z-v.z)*.12,0.,1.)*smoothstep(near*.17,near,-VERTEX.z);
 ALBEDO=mix(COLOR.rgb*lit*shade,core,column?smoothstep(.45,.0,y+.35*(1.-puff))*(.25+.75*puff*puff):0.);
 ALPHA=a*COLOR.a*density;
}
