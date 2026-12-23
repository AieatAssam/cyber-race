shader_type spatial;
render_mode unshaded;
#include "res://lod.gdshaderinc"
#include "res://tube.gdshaderinc"
uniform vec4 tint:source_color;
uniform float power;
varying float flux;
varying vec3 off;
varying float reach;
void vertex(){
 vec3 delta=vec3(UV,UV2.x);
 vec3 size=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
 float pixel=clamp(-(MODELVIEW_MATRIX*vec4(VERTEX,1.)).z/max(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]),1.),0.,.55);
 vec3 radius=abs(delta)*size;
 off=delta*size;
 reach=length(off);
 vec3 gain=vec3(1.)+smoothstep(vec3(.006),vec3(.035),radius)*max(vec3(0.),1.32*pixel/max(radius,vec3(.01))-1.);
 VERTEX+=delta*(gain-1.);
 float nl=length(NORMAL);
 vec3 n=nl>.001?NORMAL/nl:vec3(0.,1.,0.);
 float area_gain=length(vec3(n.x*gain.y*gain.z,n.y*gain.x*gain.z,n.z*gain.x*gain.y));
 flux=1./max(area_gain,1.);
}
void fragment(){
 if(lod_hidden(FRAGCOORD.xy,CAMERA_POSITION_WORLD))discard;
 // Corners carry the offset from the centre line, so its length dips towards the middle of a face.
 float k=length(off)/max(reach,.0001);
 ALBEDO=tube(tint.rgb,power,clamp(2.-2.*k*k,0.,1.))*flux;
}
