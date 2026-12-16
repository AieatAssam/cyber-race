shader_type spatial;
// Spectators: instance colour is the clothing; they sway, and jump and wave as the car passes.
uniform vec3 car=vec3(0.);
varying float skin;
void vertex(){
 vec3 w=(MODEL_MATRIX*vec4(0.,0.,0.,1.)).xyz;
 float id=float(INSTANCE_ID);
 float cheer=1.-smoothstep(25.,110.,distance(w,car));
 float ph=TIME*(2.+fract(id*.37)*2.)+id;
 VERTEX.x+=sin(ph)*.05*VERTEX.y;
 VERTEX.y+=cheer*abs(sin(TIME*9.+id*1.3))*.35;
 // Arms (vertices out to the side, above the shoulders) wave when cheering.
 if(abs(VERTEX.x)>.24) VERTEX.y+=cheer*(.5+.25*sin(TIME*14.+id));
 skin=step(1.42,VERTEX.y);
}
void fragment(){
 ALBEDO=mix(COLOR.rgb,vec3(.85,.66,.52),skin);
 ROUGHNESS=.8;
 EMISSION=COLOR.rgb*.12;
}
