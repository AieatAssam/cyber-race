shader_type spatial;
render_mode unshaded,depth_draw_never;
// kits.py stores each part's offset from its own centre in the UVs, so any fan finds its hub.
varying vec2 hub;
varying float radius;
void vertex(){
 hub=vec2(UV.x*sign(VERTEX.x),UV2.x);
 radius=length(hub);
}
void fragment(){
 float r=length(hub)/radius*2.2;
 // Fast blades smear into soft arcs, denser and dimmer towards the tip.
 float phase=atan(hub.y,hub.x)*5.+TIME*28.+r;
 ALBEDO=vec3(.36,.68,.86);
 ALPHA=smoothstep(.29,.66,r)*(.13+.05*cos(phase)+.03*cos(phase*2.+1.7)-.03*r/2.2+.012*sin(r*9.));
}
