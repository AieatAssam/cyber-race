shader_type spatial;
render_mode unshaded;
uniform vec4 tint:source_color;
uniform float radius=.02;
varying float flux;
void vertex(){
 float pixel=clamp(-1.28*(MODELVIEW_MATRIX*vec4(VERTEX,1.)).z/(VIEWPORT_SIZE.y*PROJECTION_MATRIX[1][1]),radius,.16);
 VERTEX+=NORMAL*(pixel-radius);
 flux=radius/pixel;
}
void fragment(){
 ALBEDO=tint.rgb*flux;
}
