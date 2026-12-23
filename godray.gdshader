shader_type spatial;
render_mode blend_add,unshaded,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
// Light shafts under the surface: soft vertical bands that waver, brightest at the top.
// The scene's fog would add its own colour over the whole card and square off the shaft, so the water dims it here.
uniform float strength=1.;
uniform float thick=.01;
varying float seed;
void vertex(){seed=MODEL_MATRIX[3].x*.07+MODEL_MATRIX[3].z*.031;}
void fragment(){
 float band=sin(UV.x*9.+seed+sin(TIME*.4+seed)*1.5)*.5+.5;
 band*=sin(UV.x*23.-TIME*.3+seed*3.)*.3+.7;
 float side=pow(sin(UV.x*3.14159),1.6);
 float fade=smoothstep(0.,.25,UV.y)*(1.-smoothstep(.6,1.,UV.y));
 float d=length(VERTEX);
 ALBEDO=vec3(.35,.8,.75)*band*side*fade*strength*.18*smoothstep(6.,30.,d)*exp(-d*thick);
}
