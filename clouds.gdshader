shader_type spatial;
render_mode unshaded,cull_disabled;
uniform sampler2D field : repeat_enable,filter_linear_mipmap_anisotropic;
uniform vec3 origin;
varying vec3 world;
void vertex(){
 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 VERTEX.y+=textureLod(field,world.xz*.00053,0.).r*29.;
}
void fragment(){
 vec2 p=world.xz*.00053+vec2(TIME*.0009,0.);
 float v=texture(field,p).r*.64+texture(field,p*3.).r*.26+texture(field,p*9.).r*.1;
 ALBEDO=mix(vec3(.12,.155,.32),vec3(1.85,1.06,.74),smoothstep(.24,.78,v));
 ALPHA=smoothstep(.21,.47,v)*smoothstep(210.,530.,distance(origin,world))*smoothstep(249.,275.,CAMERA_POSITION_WORLD.y);
}
