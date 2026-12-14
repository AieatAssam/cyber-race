shader_type spatial;
render_mode unshaded;
#include "res://coverage.gdshaderinc"
varying vec4 ink;
void vertex(){ ink=INSTANCE_CUSTOM; }
void fragment(){
 vec2 q=UV-.5;
 float fade=1.-smoothstep(190.,490.,length(VERTEX));
 vec2 mark=(q+vec2(0.,.22))*vec2(1.,2.);
 float arc=abs(length(mark)-.26);
 float icon=(1.-edge_aa(.039,arc))*edge_aa(-.19,mark.x+mark.y);
 icon+=band((mark.x-mark.y)*5.,.47)*(1.-edge_aa(.18,length(mark)));
 float reach=.26+.11*sin(floor(q.y*14.)*5.+ink.w)*(1.-smoothstep(.12,.54,fwidth(q.y)*14.));
 float text=band(q.y*14.,.4)*edge_aa(.01,q.y)*edge_aa(abs(q.x),reach);
 float border=edge_aa(.438,max(abs(q.x),abs(q.y)));
 ALBEDO=vec3(.009,.018,.042)+ink.rgb*fade*(icon+.46*text+.69*border);
}
