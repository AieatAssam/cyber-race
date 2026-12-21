shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
// One shell: every spark is a camera-facing streak between where it is and where it just was.
// NORMAL is its direction, UV.x -1..1 across, UV.y 0 tail .. 1 head, UV2 two random numbers.
instance uniform vec4 tint:source_color=vec4(1.);
instance uniform float age=0.; // 0 burst .. 1 gone
instance uniform float reach=26.;
varying vec2 rnd;
varying float fade;
vec3 at(vec3 dir,float t){
 // Drag stops the spark early, then it only sinks.
 return dir*reach*(.72+.28*rnd.x)*(1.-exp(-4.2*t))-vec3(0.,reach*.62*t*t,0.);
}
void vertex(){
 rnd=UV2;
 vec3 head=at(NORMAL,age),tail=at(NORMAL,max(0.,age-.05-.07*rnd.y));
 vec3 p=(MODELVIEW_MATRIX*vec4(mix(tail,head,UV.y),1.)).xyz;
 vec3 along=mat3(MODELVIEW_MATRIX)*(head-tail+vec3(0.,.001,0.));
 vec3 side=normalize(cross(along,p)+vec3(1e-5));
 float w=max(.2,-p.z*2.4/(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1])));
 fade=min(1.,.2/w*2.);
 POSITION=PROJECTION_MATRIX*vec4(p+side*UV.x*w,1.);
}
void fragment(){
 float life=1.-smoothstep(.45+.4*rnd.x,.62+.38*rnd.x,age);
 float twinkle=mix(1.,step(.45,fract(rnd.y*37.+age*(19.+rnd.x*23.))),smoothstep(.45,.75,age));
 vec3 hot=mix(vec3(1.,.95,.85)*2.2,tint.rgb*1.7,smoothstep(.02,.16,age));
 hot=mix(hot,vec3(1.,.42,.12),smoothstep(.55,.95,age)*.6);
 ALBEDO=hot*life*twinkle*fade*pow(UV.y,1.8)*(1.-UV.x*UV.x)*7.;
}
