shader_type spatial;
render_mode cull_disabled,depth_draw_never;
// Foam left running across the deck after a wave breaks: a white lace sheet that slides
// landward (UV.y 0 seaward .. 1 landward) and drains away as `t` runs 0..1.
uniform float t=1.;
float h21(vec2 q){return fract(sin(dot(q,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 q){vec2 i=floor(q),f=fract(q);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
void fragment(){
 vec2 w=UV*vec2(60.,26.);
 float front=t*1.3;
 float lace=smoothstep(.45,.7,vn(w*.6-vec2(0.,t*14.))*.6+vn(w*2.1)*.4);
 float body=smoothstep(front,front-.25,UV.y)*sin(3.14159*UV.x);
 ALBEDO=mix(vec3(.12,.24,.22),vec3(.9,.94,.95),lace);
 ALPHA=body*(.35+.6*lace)*(1.-smoothstep(.4,1.,t));
 ROUGHNESS=.3;
}
