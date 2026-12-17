shader_type spatial;
// moon_farm.glb people. Vertex colour is white, so COLOR is the instance colour (clothing).
// UV.x part: 0 top, 1 skin, 2 hair, 3 trousers, 4 shoes. UV.y arm weight from the shoulder.
uniform vec3 car=vec3(0.);
varying float part;
varying float seed;
void vertex(){
 part=UV.x;
 vec3 w=(MODEL_MATRIX*vec4(0.,0.,0.,1.)).xyz;
 float id=float(INSTANCE_ID);
 seed=fract(sin(id*12.9898+w.x)*43758.5453);
 float cheer=1.-smoothstep(25.,110.,distance(w,car));
 float ph=TIME*(2.+seed*2.)+id;
 VERTEX.x+=sin(ph)*.03*VERTEX.y;
 VERTEX.y+=cheer*abs(sin(TIME*8.+id*1.3))*.25;
 // Arms pump and wave: the hand end swings sideways and up when the car is close.
 VERTEX.x+=UV.y*sign(VERTEX.x)*(.06+cheer*.12)*sin(TIME*(3.+cheer*9.)+id);
 VERTEX.y+=UV.y*cheer*.12*sin(TIME*11.+id);
}
void fragment(){
 vec3 skin=mix(vec3(.93,.74,.6),vec3(.36,.22,.14),seed);
 vec3 hair=mix(vec3(.07,.05,.04),vec3(.55,.38,.2),step(.75,fract(seed*7.31)));
 vec3 c=COLOR.rgb;
 if(part>.5 && part<1.5) c=skin;
 else if(part>1.5 && part<2.5) c=hair;
 else if(part>2.5 && part<3.5) c=mix(c,vec3(.1,.12,.18),.65);
 else if(part>3.5) c=vec3(.12);
 ALBEDO=c;
 ROUGHNESS=.8;
}
