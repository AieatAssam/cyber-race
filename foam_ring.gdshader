shader_type spatial;
render_mode cull_disabled,depth_draw_never,shadows_disabled;
// Foam where the calm sea laps the Halcyon structures: a lacy ring round each footing.
// The quad spans 2x the footing radius; r is 1 at the footing edge.
float h21(vec2 q){return fract(sin(dot(q,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 q){vec2 i=floor(q),f=fract(q);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
varying vec3 wp;
void vertex(){ wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment(){
 float r=length(UV*2.-1.)*2.;
 float band=smoothstep(.85,1.,r)*(1.-smoothstep(1.,1.9,r));
 float lace=smoothstep(.4,.75,vn(wp.xz*.35+TIME*.3)*.6+vn(wp.xz*1.3-TIME*.5)*.4);
 ALBEDO=vec3(.92,.96,.97);
 ALPHA=band*(.25+.75*lace)*.85;
 ROUGHNESS=.4;
}
