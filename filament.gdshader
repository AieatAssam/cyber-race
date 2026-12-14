shader_type spatial;
render_mode unshaded;
uniform vec4 tint : source_color;
uniform float power;
varying float coverage;
void vertex(){
 // Unit box batches only. Preserve integrated flux as the narrow axes widen.
 vec3 metres=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
 float pixel=2.6*max(0.,-MODELVIEW_MATRIX[3].z)/(VIEWPORT_SIZE.y*PROJECTION_MATRIX[1][1]);
 vec3 scale=max(vec3(1.),min(pixel,.92)/max(metres,vec3(.001)));
 VERTEX*=scale;
 coverage=1./max(scale.x,max(scale.y,scale.z));
}
void fragment(){
 ALBEDO=tint.rgb*power*coverage*(1.-.19*smoothstep(.28,.5,abs(UV.y-.5)));
}
