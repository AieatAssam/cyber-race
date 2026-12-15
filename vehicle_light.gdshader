shader_type spatial;
render_mode unshaded;
uniform vec4 tint:source_color;
uniform float radius=.02;
varying float flux;
void vertex(){
 vec4 view_pos=MODELVIEW_MATRIX*vec4(VERTEX,1.);
 float depth=max(-view_pos.z,.001);
 float proj_y=max(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]),1.);
 float target_r=1.15*depth/proj_y;
 float max_r=clamp(radius*5.,.032,.12);
 float pixel=clamp(target_r,radius,max_r);
 float v_len=length(view_pos.xyz);
 vec3 view_dir=v_len>1e-5?view_pos.xyz/v_len:vec3(0.,0.,-1.);
 vec3 view_n_raw=(MODELVIEW_MATRIX*vec4(NORMAL,0.)).xyz;
 float n_len=length(view_n_raw);
 vec3 view_n=n_len>1e-5?view_n_raw/n_len:vec3(0.,0.,1.);
 vec3 perp_n=view_n-view_dir*dot(view_n,view_dir);
 VERTEX+=inverse(mat3(MODELVIEW_MATRIX))*(perp_n*(pixel-radius));
 flux=radius/max(target_r,radius);
}
void fragment(){
 ALBEDO=tint.rgb*flux;
}
