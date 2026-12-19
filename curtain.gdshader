shader_type spatial;
render_mode blend_mix,unshaded,cull_disabled,depth_draw_never;
// Pressure curtain: a vertical wall of held water. Falling sheets, a hex pressure lattice
// near the gate, refraction of what lies behind, and a flash ring where the car breaks it.
uniform sampler2D screen:hint_screen_texture,filter_linear_mipmap;
uniform float flash=0.;
uniform float size_x=60.;
varying vec2 lp;
void vertex(){lp=VERTEX.xy;}
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
uniform float optics=1.;
void fragment(){
 float t=TIME;
 float fall=vn(vec2(lp.x*.6,lp.y*.08+t*2.2))*.6+vn(vec2(lp.x*2.,lp.y*.25+t*4.))*.4;
 vec2 off=vec2(fall-.5,vn(lp*.3+t)-.5)*.045;
 vec3 behind=textureLod(screen,SCREEN_UV+off*optics,1.5*optics).rgb;
 float edge=smoothstep(size_x,size_x-12.,abs(lp.x));
 float streak=smoothstep(.62,.9,fall);
 float ring=0.;
 float r=length(lp-vec2(0.,1.5));
 ring=flash*smoothstep(3.,0.,abs(r-(1.-flash)*28.));
 vec3 c=behind*vec3(.65,.95,1.)+vec3(.25,.7,.8)*(.25+streak*.9)+vec3(.8,1.,1.)*(ring*2.5+flash*.6);
 ALBEDO=c;
 ALPHA=edge*clamp(.55+.35*streak+ring,0.,1.);
}
