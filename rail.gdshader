shader_type spatial;
render_mode unshaded,cull_disabled;
varying float flux;
void vertex(){
 // UV.x is the signed height from the centre of the continuous ribbon.
 float radius=min(.72,max(.088,-(MODELVIEW_MATRIX*vec4(VERTEX,1.)).z*1.5/(VIEWPORT_SIZE.y*PROJECTION_MATRIX[1][1])));
 VERTEX+=NORMAL*(radius-.088)*UV.x;
 flux=.088/radius;
}
void fragment(){
 ALBEDO=vec3(.116,1.64,2.33)*flux*(1.-.36*smoothstep(.48,1.,abs(UV.x)));
}
