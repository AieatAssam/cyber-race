shader_type spatial;
render_mode unshaded,fog_disabled,shadows_disabled;
// The nearest kilometre of the cloud sea as real relief: the sky draws the same billows farther out, but has no motion
// vectors, so close heads would smear as the car passes them.
#include "res://hekla_cloud.gdshaderinc"
varying vec3 wp;
void vertex(){
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 VERTEX.y+=deck-wp.y+cloud_at(wp.xz,TIME,1.5).r*RELIEF;
}
void fragment(){
 float tt=length(VERTEX);
 float lod=log2(max(tt*.0007,1.));
 ALBEDO=cloud_light(cloud_at(wp.xz,TIME,lod),wp.xz,TIME,lod,tt,1.);
}
