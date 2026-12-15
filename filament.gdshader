shader_type spatial;
render_mode unshaded;
uniform vec4 tint : source_color;
uniform float power;
varying float coverage;
void vertex(){
 // Unit box batches only. Preserve integrated flux as the narrow axes widen.
 vec3 metres=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
 float depth=max(0.,-(MODELVIEW_MATRIX*vec4(VERTEX,1.)).z);
 float pixel=2.6*depth/max(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]),1.);
 vec3 scale=max(vec3(1.),min(pixel,.92)/max(metres,vec3(.001)));
 VERTEX*=scale;
 float nl=length(NORMAL);
 vec3 n=nl>.001?NORMAL/nl:vec3(0.,1.,0.);
 float area_gain=length(vec3(n.x*scale.y*scale.z,n.y*scale.x*scale.z,n.z*scale.x*scale.y));
 coverage=1./max(area_gain,1.);
}
void fragment(){
 ALBEDO=tint.rgb*power*coverage*(1.-.19*smoothstep(.28,.5,abs(UV.y-.5)));
}
