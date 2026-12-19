shader_type spatial;
render_mode blend_add,unshaded,cull_disabled,depth_draw_never;
uniform vec4 tint:source_color;
uniform float power;
void fragment(){
 float v=UV.y;
 float width=1.-abs(dot(NORMAL,VIEW));
 float wave=sin(v*31.-TIME*43.);
 float radius=.95+.09*wave;
 float core=1.-smoothstep(.0,radius*.55,width);
 float sheath=1.-smoothstep(.0,radius+.22,width);
 float fade=(1.-v)*(1.-v);
 ALBEDO=tint.rgb*(2.6+.4*wave)+vec3(.70,.88,1.)*core*fade*2.;
 ALPHA=sheath*fade*power*(.64+.09*sin(TIME*47.+v*15.));
}
