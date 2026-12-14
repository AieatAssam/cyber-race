shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
#include "res://coverage.gdshaderinc"
void vertex(){
 VERTEX.y*=1.+.16*sin(TIME*2.+MODEL_MATRIX[3].z);
}
void fragment(){
 float rim=pow(1.-abs(dot(VIEW,NORMAL)),2.);
 float vein=band(UV.x*16.+sin(UV.y*13.+TIME)*.23,.125);
 ALBEDO=mix(vec3(.046,.46,1.67),vec3(2.28,.038,.72),rim+.38*vein);
 ALPHA=.39+.36*rim+.11*vein;
}
