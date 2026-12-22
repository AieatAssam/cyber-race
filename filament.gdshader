shader_type spatial;
render_mode unshaded;
#include "res://tube.gdshaderinc"
uniform vec4 tint : source_color;
uniform float power;
varying float coverage;
varying vec3 local;
varying vec3 span;
void vertex(){
 // Unit box batches only. Preserve integrated flux as the narrow axes widen.
 vec3 metres=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
 float depth=max(0.,-(MODELVIEW_MATRIX*vec4(VERTEX,1.)).z);
 float pixel=2.6*depth/max(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]),1.);
 vec3 scale=max(vec3(1.),min(pixel,.92)/max(metres,vec3(.001)));
 local=VERTEX;
 span=metres;
 VERTEX*=scale;
 float nl=length(NORMAL);
 vec3 n=nl>.001?NORMAL/nl:vec3(0.,1.,0.);
 float area_gain=length(vec3(n.x*scale.y*scale.z,n.y*scale.x*scale.z,n.z*scale.x*scale.y));
 coverage=1./max(area_gain,1.);
}
void fragment(){
 // Across the tube is whichever short side of the box runs along this face.
 vec3 q=abs(local)*2.;
 float along=max(span.x,max(span.y,span.z));
 vec3 narrow=step(span,vec3(along*.999))*step(q,vec3(.995));
 float off=max(q.x*narrow.x,max(q.y*narrow.y,q.z*narrow.z));
 // Diffusers come in 3 m lengths with a thin dark joint, lost in the distance.
 float run=dot(local*span,step(vec3(along*.999),span));
 float joint=abs(fract(run/3.)-.5)*3.;
 float soft=fwidth(run)+.012;
 joint=1.-.6*(1.-smoothstep(.0,soft,joint))*(1.-smoothstep(.03,.3,soft));
 ALBEDO=tube(tint.rgb,power,1.-off*off)*coverage*joint;
}
