shader_type spatial;
render_mode unshaded;
varying float flux;
varying float elevation;
void vertex(){
 vec2 hub=vec2(sign(VERTEX.x)*6.,0.);
 vec2 axis=normalize(VERTEX.xz-hub);
 vec3 delta=VERTEX-vec3(hub.x+axis.x*2.2,0.,axis.y*2.2);
 float width=max(.001,length(MODEL_MATRIX[0].xyz)*.187);
 float pixel=-1.32*(MODELVIEW_MATRIX*vec4(VERTEX,1.)).z/(VIEWPORT_SIZE.y*PROJECTION_MATRIX[1][1]);
 float gain=clamp(pixel/width,1.,4.);
 VERTEX+=delta*(gain-1.);
 flux=1./gain;
 elevation=abs(delta.y)/.187;
}
void fragment(){
 float halo=exp(-4.*(1.-min(elevation,1.)));
 ALBEDO=flux*(vec3(.011,.062,.093)+vec3(.017,.68,1.14)*halo);
}
