shader_type spatial;
// Tube light strips. The ceiling rib lights are off (dark tube, lit by the cars); only the
// low guide lines along the road edge glow, faintly.
uniform float guide=1.2;
varying float y;
void vertex(){y=VERTEX.y;}
void fragment(){
 float low=1.-step(1.,y);
 ALBEDO=mix(vec3(.04,.06,.07),vec3(.3,1.,.95)*.3,low);
 ROUGHNESS=.4;
 EMISSION=vec3(.3,1.,.95)*guide*low;
}
