shader_type spatial;
render_mode cull_disabled,depth_draw_never;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
 float phase=local.z*92.+sin(local.y*7.+TIME*3.);
 float foam=mix(.5+.5*cos(phase),.5,smoothstep(1.,5.,fwidth(phase)));
 float spray=pow(1.-smoothstep(-.5,-.23,local.y),2.);
 ALBEDO=vec3(.055,.31,.44);
 EMISSION=vec3(.04,.49,.72)*(.55+foam)+vec3(.36,.56,.63)*spray;
 ROUGHNESS=.26;
 ALPHA=(.38+.17*foam+.24*spray)*(1.-smoothstep(.39,.5,abs(local.z)));
}
