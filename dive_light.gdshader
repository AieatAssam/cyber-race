shader_type spatial;
render_mode unshaded,cull_disabled;
// Dive-tunnel light rails: a steady glow with bright pulses running down the bore.
uniform float motion=1.;
uniform vec2 axis=vec2(0.,-1.);
varying vec3 at;
void vertex(){at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 float run=dot(at.xz,axis);
 float pulse=pow(.5+.5*cos(6.2831*fract(run/72.-TIME*2.4*motion)),10.);
 // Dozens of rings line up in the distance: let each fade so the bore keeps its depth.
 float far=smoothstep(30.,170.,-VERTEX.z);
 ALBEDO=vec3(.22,1.,.93)*(1.1+4.5*pulse*motion)*mix(1.,.14,far);
}
