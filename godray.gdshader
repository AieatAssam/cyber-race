shader_type spatial;
render_mode blend_add,unshaded,cull_disabled,depth_draw_never,shadows_disabled;
// Light shafts under the surface: soft vertical bands that waver, brightest at the top.
uniform float strength=1.;
varying float seed;
void vertex(){seed=MODEL_MATRIX[3].x*.07+MODEL_MATRIX[3].z*.031;}
void fragment(){
 float band=sin(UV.x*9.+seed+sin(TIME*.4+seed)*1.5)*.5+.5;
 band*=sin(UV.x*23.-TIME*.3+seed*3.)*.3+.7;
 float side=sin(UV.x*3.14159);
 float fade=smoothstep(0.,.25,UV.y)*(1.-smoothstep(.6,1.,UV.y));
 float d=length(VERTEX);
 ALBEDO=vec3(.35,.8,.75)*band*side*fade*strength*.18*smoothstep(6.,30.,d);
}
