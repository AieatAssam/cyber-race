shader_type spatial;
render_mode ambient_light_disabled,cull_disabled,depth_draw_never;
uniform bool splash;
varying float flux;
void vertex(){
 vec3 axis=splash?vec3(0.,1.,0.):vec3(-.28,1.,-.75);
 vec3 to_cam=normalize(transpose(mat3(MODELVIEW_MATRIX))*(-MODELVIEW_MATRIX[3].xyz));
 vec3 up=normalize(axis);
 vec3 right=cross(up,to_cam);
 float rl=length(right);
 right=rl>.001?right/rl:vec3(1.,0.,0.);
 float half_w=max(abs(VERTEX.x),.0001);
 float depth=max(0.,-(MODELVIEW_MATRIX*vec4(axis*VERTEX.y,1.)).z);
 float half_px=depth/max(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]),1.);
 float target_hw=min(max(half_w,.65*half_px),.045);
 float sx=VERTEX.x>=0.?1.:-1.;
 VERTEX=axis*VERTEX.y+right*(sx*target_hw);
 NORMAL=normalize(cross(right,up));
 flux=half_w/target_hw;
}
void light(){
 float silver=LIGHT_IS_DIRECTIONAL?.095:.42;
 DIFFUSE_LIGHT+=ALBEDO*min(ATTENUATION*LIGHT_COLOR,vec3(1.5))*silver;
}
void fragment(){
 vec2 q=2.*UV-1.;
 float brightness=1.-smoothstep(.05,1.,abs(q.x));
 brightness*=1.-smoothstep(.03,1.,abs(q.y));
 ALBEDO=vec3(.43,.69,1.);
 ALPHA=brightness*(splash?.49:.21)*flux*smoothstep(.75,4.,length(VERTEX))*(1.-smoothstep(22.,49.,length(VERTEX)));
}
