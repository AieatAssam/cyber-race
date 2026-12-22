shader_type spatial;
render_mode blend_mix,depth_draw_never,cull_disabled,shadows_disabled;
// Regolith thrown by mining in vacuum. Each card is a slug of loose grains turned to the camera about its own line of flight,
// so overlapping cards read as one falling stream, never as puffs.
varying vec2 seed;
void vertex(){
 float sc=length(MODEL_MATRIX[0].xyz);
 vec3 at=MODEL_MATRIX[3].xyz;
 vec3 along=normalize(MODEL_MATRIX[1].xyz);
 vec3 side=normalize(cross(along,CAMERA_POSITION_WORLD-at)+vec3(1e-4,0.,0.));
 VERTEX=(VIEW_MATRIX*vec4(at+(side*VERTEX.x+along*VERTEX.y*2.6)*sc,1.)).xyz;
 NORMAL=vec3(0.,0.,1.);
 MODELVIEW_MATRIX=mat4(1.);
 seed=vec2(float(INSTANCE_ID)*7.31,float(INSTANCE_ID)*3.17);
}
float grain(vec2 c){ return fract(sin(dot(c,vec2(12.9898,78.233)))*43758.5453); }
void fragment(){
 vec2 p=UV-.5;
 float body=smoothstep(.5,.05,abs(p.x))*smoothstep(.5,.1,abs(p.y));
 vec2 cell=UV*vec2(22.,30.);
 vec2 id=floor(cell);
 float g=grain(id+seed);
 float dotted=step(1.-.55*body,g)*smoothstep(.5,.25,length(fract(cell)-.5));
 // Grains smaller than a pixel average out to a thin veil.
 float near=clamp(1.3-length(fwidth(cell)),0.,1.);
 ALBEDO=vec3(.6,.585,.55)*(.75+.5*g*near);
 ROUGHNESS=1.;
 SPECULAR=0.;
 BACKLIGHT=vec3(.45); // loose grains catch the sun from any side
 ALPHA=mix(body*.42,dotted,near)*COLOR.a;
}
