shader_type spatial;
render_mode unshaded,depth_draw_never;
varying vec2 hub;
void vertex(){hub=vec2(abs(VERTEX.x)-6.,VERTEX.z);}
void fragment(){
 float r=length(hub);
 float phase=atan(hub.y,hub.x)*5.+TIME*28.+r;
 ALBEDO=vec3(.36,.68,.86);
 ALPHA=smoothstep(.29,.66,r)*(.126+.043*cos(phase)+.064*sin(r*14.));
}
