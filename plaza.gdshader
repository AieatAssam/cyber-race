shader_type spatial;
// Dome floor. farm=0: dark stone paving with planted beds and lit ring joints. farm=1: turned soil between
// steel duckboard rings. Both stay lit concrete along the wall, so the entrances read.
uniform float farm=0.;
uniform vec3 centre=vec3(0.);
uniform float radius=250.;
uniform sampler2D stone:repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D moss:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D soil:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void fragment(){
 vec2 p=wp.xz-centre.xz;
 float r=length(p);
 float fw=length(fwidth(wp.xz));
 vec4 s=texture(stone,wp.xz*.31);
 float wear=texture(stone,wp.xz*.043).b;
 // Running-bond slabs, 2.4 x 1.2 m; the joints fade before they alias.
 vec2 slab=wp.xz/vec2(2.4,1.2);
 slab.x+=.5*mod(floor(slab.y),2.);
 vec2 e=(.5-abs(fract(slab)-.5))*vec2(2.4,1.2);
 float joint=(1.-smoothstep(.01,.03+fw,min(e.x,e.y)))*(1.-smoothstep(.1,.5,fw));
 vec3 pave=vec3(.115,.115,.12)*(.75+.5*hash(floor(slab)))*(.55+.9*wear)*(1.-joint*.7);
 // Beds: long curved drifts, never squares.
 float field=sin(atan(p.x,p.y)*7.+sin(r*.045)*2.)*sin(r*.105)+(wear-.5)*.5;
 float bed=smoothstep(.12,.16,field)*(1.-farm);
 vec3 green=texture(moss,wp.xz*.16).rgb*vec3(.42,.5,.34);
 vec3 earth=texture(soil,wp.xz*.2).rgb*.4;
 float board=smoothstep(.86,.87,fract(r/12.))*farm;
 vec3 col=mix(mix(pave,green,bed),mix(earth,pave*1.3,board),farm);
 float kerb=smoothstep(.09,.12,field)*(1.-smoothstep(.16,.19,field))*(1.-farm);
 col=mix(col,vec3(.24),kerb);
 float outer=smoothstep(radius-18.,radius-16.,r);
 col=mix(col,pave*1.4,outer);
 float ring=1.-smoothstep(.05,.09+fw,abs(fract(r/36.)-.5)*36.);
 vec3 light=vec3(1.,.68,.36)*ring*(1.-bed)*(1.-farm)*(1.-outer)*1.6*(1.-smoothstep(.2,.8,fw));
 // The disc edge is a retaining wall with a light line along its top.
 vec3 wn=(INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz;
 float side=1.-smoothstep(.3,.6,abs(wn.y));
 col=mix(col,vec3(.2)*(.6+.8*s.b),side);
 light+=vec3(.5,.85,1.)*side*smoothstep(-.12,-.02,wp.y-centre.y+.26)*3.;
 ALBEDO=col*(.7+.6*s.b);
 float planted=max(bed,farm*(1.-board))*(1.-outer);
 ROUGHNESS=mix(.32+.35*wear,.95,planted);
 SPECULAR=mix(.5,.1,planted);
 AO=s.a;
 EMISSION=light;
}
