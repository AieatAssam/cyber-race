shader_type spatial;
// Colony floor. farm=0: pale paving with lit seams and lawns. farm=1: dark soil beds, paths and water channels.
uniform float farm=0.;
uniform vec3 centre=vec3(0.);
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
void fragment(){
 vec2 p=wp.xz-centre.xz;
 float r=length(p);
 vec2 tile=fract(wp.xz/2.4);
 float seam=1.-smoothstep(0.,.04,min(min(tile.x,1.-tile.x),min(tile.y,1.-tile.y)));
 float lawn=step(.55,hash(floor(wp.xz/18.)));
 float rings=smoothstep(11.5,11.85,abs(fract(r/24.)-.5)*24.);
 vec3 pave=mix(vec3(.62,.6,.56),vec3(.2,.42,.14),lawn)*(1.-seam*.25);
 vec3 soil=mix(vec3(.16,.1,.06),vec3(.3,.25,.18),step(.82,fract(r/9.)));
 float water=smoothstep(16.6,17.2,abs(fract(r/36.)-.5)*36.);
 vec3 col=mix(pave,soil,farm);
 col=mix(col,vec3(.1,.35,.45),water*farm);
 ALBEDO=col;
 ROUGHNESS=mix(.7,.08,water*farm);
 EMISSION=mix(vec3(.5,.85,1.),vec3(.2,.6,1.),farm)*rings*(1.-lawn*(1.-farm))*1.5;
}
