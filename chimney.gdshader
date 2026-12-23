shader_type spatial;
render_mode blend_premul_alpha,unshaded,depth_draw_never,shadows_disabled,fog_disabled;
// Laid over a vent chimney: the glow of its own mouths running down the crust, so the plume above has something to stand on.
// The tube's floor hides the foot, so the crust sinks into the dark just above that line instead of ending on it.
varying vec3 at;
varying vec3 up;
varying vec3 world;
void vertex(){at=VERTEX;world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;up=NORMAL;VERTEX+=NORMAL*.01;}
void fragment(){
 float glow=exp(-max(7.-at.y,0.)*.75)+.10*exp(-max(at.y,0.)*.5);
 float rim=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
 vec3 v=world-CAMERA_POSITION_WORLD; float seen=smoothstep(-.025,.04,v.y/max(length(v.xz),1.));
 ALPHA=1.-seen;
 ALBEDO=seen*(vec3(.85,.27,.06)*glow*(.35+.65*clamp(up.y+.4,0.,1.))+vec3(.02,.075,.085)*(.25+rim))*exp(-length(VERTEX)*.012);
}
