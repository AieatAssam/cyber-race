shader_type spatial;
uniform float center_height;
varying vec3 position;
void vertex(){
 position=VERTEX+vec3(0.,center_height,0.);
 // Lift the crown above the helmet and blend it back into the sill.
 VERTEX.y+=.112*smoothstep(.8,1.12,position.y);
}
void fragment(){
 float edge=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.);
 float gasket=1.-smoothstep(.79,.85,position.y);
 ALBEDO=mix(vec3(.004,.014,.033),vec3(.022,.12,.17),edge)*(1.-.75*gasket);
 METALLIC=.48;
 ROUGHNESS=.098+.21*gasket;
 CLEARCOAT=.96;
 CLEARCOAT_ROUGHNESS=.085;
 ALPHA=.91+.09*max(edge,gasket);
}
