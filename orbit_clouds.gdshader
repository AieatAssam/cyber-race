shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform float layer;
varying vec3 world_pos;
void vertex(){
 world_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
 vec2 p=world_pos.xz*.0016+layer*.27;
 float broad=texture(field,p).r;
 float density=broad*.71+texture(field,p*3.8).r*.21+texture(field,p*13.).r*.08;
 float rim=smoothstep(.34,.56,density);
 vec3 dawn=mix(vec3(.17,.29,.55),vec3(1.72,1.37,1.19),rim);
 ALBEDO=dawn+vec3(.35,.32,.22)*smoothstep(.51,.64,broad);
 float dist=length(VERTEX);
 ALPHA=smoothstep(.28,.57,density)*.76*smoothstep(14.,85.,dist)*(1.-smoothstep(1150.,1950.,dist));
}
