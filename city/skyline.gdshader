shader_type spatial;
// Frames, fins, plant and stone of the skyline towers, never seen from closer than a street away.
varying flat vec2 kind; // 0 alloy, 1 dark, 2 stone; tower seed
varying float height;
void vertex(){
 kind=vec2(floor(UV.x+.5),INSTANCE_CUSTOM.z);
 height=(MODEL_MATRIX*vec4(VERTEX,1.)).y;
}
void fragment(){
 vec3 paint=kind.x<.5?vec3(.21,.27,.34):(kind.x<1.5?vec3(.019,.029,.050):vec3(.31,.25,.21));
 // Joints between storey-high panels, gone before they are a pixel tall.
 float joint=smoothstep(.06,.02,abs(fract(height/3.9)-.5))*(1.-smoothstep(.05,.2,fwidth(height)));
 ALBEDO=paint*(.86+.28*fract(kind.y*13.7))*(1.-.35*joint);
 METALLIC=kind.x>1.5?.04:.6;
 ROUGHNESS=kind.x>1.5?.84:.36;
}
