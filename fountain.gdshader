shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
// A water jet as one camera-facing ribbon along its arc (NORMAL carries the arc's tangent).
// UV.x -1..1 across, UV.y 0..1 along the flight, UV2.x a seed. It leaves the nozzle as a
// clear rod, tears into clumps near the top and lands as falling drops, lit from the pool.
varying float along;
float h(vec2 p){vec3 q=fract(p.xyx*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);}
void vertex(){
 along=UV.y;
 vec3 p=(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
 vec3 t=normalize(mat3(MODELVIEW_MATRIX)*NORMAL);
 float sway=sin(TIME*1.7+UV2.x*9.)*.35*along*along;
 vec3 side=cross(t,normalize(p));
 side/=max(length(side),.2);
 POSITION=PROJECTION_MATRIX*vec4(p+side*(UV.x*mix(.12,.95,pow(along,.8))+sway),1.);
}
void fragment(){
 float u=abs(UV.x);
 float flow=along*26.-TIME*13.;
 float clump=vn(vec2(UV.x*2.2+UV2.x*31.,flow*.55));
 float drops=vn(vec2(UV.x*7.+UV2.x*17.,flow*1.9));
 float water=clump*.6+drops*.55;
 float torn=smoothstep(.08,.6,along);
 float body=mix(1.,smoothstep(.42,.78,water),torn)*pow(1.-u,mix(.6,1.3,torn));
 // Lamps sit in the pool: brightest at both feet of the arc, dusk sky catches the crown.
 float foot=pow(abs(along*2.-1.),2.);
 vec3 lamp=mix(vec3(.62,.5,.52),vec3(.5,.95,1.05),foot);
 ALBEDO=lamp*(.45+.75*foot)*(.7+.6*drops);
 ALPHA=clamp(body*mix(.75,.5,torn),0.,.8)*(1.-smoothstep(.95,1.,along))*smoothstep(3.,9.,-VERTEX.z);
}
