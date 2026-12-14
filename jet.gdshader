shader_type spatial;
render_mode blend_add,unshaded,cull_disabled,depth_draw_never;
uniform vec4 tint:source_color;
uniform float power;
void fragment(){
 float v=UV.y;
 float width=abs(UV.x-.5)*2.;
 float turbo=.78+.22*sin(TIME*57.+v*22.);
 float plume=(1.-smoothstep(.0,.8,width))*pow(1.-v,2.);
 ALBEDO=tint.rgb*3.+vec3(.32,.13,.44);
 ALPHA=plume*power*turbo;
}
