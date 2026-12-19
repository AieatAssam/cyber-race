shader_type spatial;
render_mode blend_add,unshaded,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
// The headlight pool laid on the road: a strip that follows the road ahead of the car.
// UV.x is -1..1 across the beam, UV.y 0 at the lamps .. 1 at the cut-off line. Bright
// hot spot, falloff with distance and water absorption, a sharp projector cut-off with a
// cold fringe, and a wet sheen that breaks into puddle glints.
uniform float strength=0.;
uniform vec3 tint:source_color=vec3(.75,.95,1.);
varying vec3 wp;
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
void vertex(){ wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment(){
 float u=abs(UV.x), v=UV.y;
 float side=1.-smoothstep(.38,1.,u);
 float near_fade=smoothstep(.0,.14,v);
 float lobes=exp(-pow(abs(u-.29)*3.4,2.));
 // Dim right under the nose (the cockpit sees it all), brightest mid-pool.
 float body=side*mix(.32+.49*lobes,.67,smoothstep(.08,.48,v))*(1.-.6*v);
 float hot=exp(-u*u*5.)*exp(-pow((v-.45)*3.,2.))*.15;
 float cut=1.-smoothstep(.78,.98,v+.055*u*u);
 // A bright projector cut-off line with a cold fringe just before it.
 float fringe=(smoothstep(.93,.968,v)*.6+smoothstep(.955,.968,v)*1.2)*cut*side;
 float puddle=smoothstep(.45,.8,vn(wp.xz*.12)+.4*vn(wp.xz*.5));
 float sheen=.7+.9*puddle*exp(-u*u*3.);
 float glint=step(.985,h21(floor(wp.xz*3.)))*puddle*side*2.;
 vec3 c=tint*((body+hot)*sheen*cut+glint*cut)+vec3(.4,.8,1.)*fringe;
 ALBEDO=c*strength*near_fade;
}
