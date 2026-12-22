shader_type spatial;
render_mode skip_vertex_transform,unshaded,cull_disabled,depth_draw_never,shadows_disabled;
// Snow in the air. Each flake hangs in the world and drifts on the wind inside a box that wraps round the lens, and is
// drawn along the path it moves past the lens in one exposure: dots when parked, long streaks at 600 km/h.
uniform vec3 box=vec3(40.,20.,60.);
uniform vec3 wind=vec3(9.,-2.,3.);
uniform vec3 vel=vec3(0.);   // the lens' velocity, m/s
uniform float shutter=.008;
uniform float size=.02;      // metres
uniform float amount=1.;
varying float fade;
vec3 h(float n){return fract(sin(vec3(n,n+31.7,n+71.3)*vec3(12.9898,78.233,37.719))*43758.5453);}
void vertex(){
 vec3 r=h(float(INSTANCE_ID)+1.);
 vec3 at=r*box+wind*(.75+.5*r.y)*TIME+.4*sin(TIME*vec3(1.1,.7,.9)+r*40.);
 vec3 mid=CAMERA_POSITION_WORLD-.38*box.z*INV_VIEW_MATRIX[2].xyz; // most of the box lies ahead
 vec3 in_box=mod(at-mid,box)-.5*box;
 at=mid+in_box-CAMERA_POSITION_WORLD;
 vec3 run=(wind-vel)*shutter;
 float dist=length(at);
 float w=max(size*(.6+.8*r.z),dist*.0009); // never under a pixel: it would crawl
 float len=max(length(run),w);
 vec3 dir=normalize(run+vec3(0.,1e-4,0.));
 vec3 side=cross(dir,at);
 side=length(side)>1e-4?normalize(side):vec3(1.,0.,0.);
 vec3 p=CAMERA_POSITION_WORLD+at+dir*VERTEX.y*(len+w)+side*VERTEX.x*w;
 VERTEX=(VIEW_MATRIX*vec4(p,1.)).xyz;
 NORMAL=vec3(0.,0.,1.);
 vec3 q=abs(in_box)/box*2.;
 // The same light spread along the streak; nothing bursts at the lens or pops at the wrap.
 fade=amount*size/w*mix(1.,.48,smoothstep(0.,1.,length(run)))*smoothstep(1.6,5.,dist)*smoothstep(1.,.8,max(q.x,max(q.y,q.z)));
 if(r.x*.999>amount) fade=0.;
}
void fragment(){
 vec2 x=UV*2.-1.;
 ALBEDO=COLOR.rgb;
 ALPHA=clamp(exp(-x.x*x.x*4.)*(1.-smoothstep(.5,1.,abs(x.y)))*fade,0.,1.);
}
