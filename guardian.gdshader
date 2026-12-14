shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
varying vec3 pos;
#include "res://coverage.gdshaderinc"
void vertex(){pos=VERTEX;}
void fragment(){
 float rim=pow(1.-abs(dot(NORMAL,VIEW)),2.);
 float scan=.5+.5*cos(pos.y*3.3+TIME*5.)*(1.-smoothstep(.29,.88,fwidth(pos.y)));
 float inlay=band(-.08*abs(pos.x)-pos.y*.1,.11)*smoothstep(1.,12.,abs(pos.x));
 ALBEDO=mix(vec3(.026,.004,.046),vec3(2.6,.25,.074),pow(abs(NORMAL.x),3.)*.66+rim*.46)+vec3(1.,.4,.06)*(inlay*.56+.13*scan);
 float veil=pow(.5+.5*sin(pos.y*.67+TIME*2.+pos.z*.24),6.);
 veil=mix(veil,.226,smoothstep(.54,2.,fwidth(pos.y)));
 ALBEDO+=vec3(.56,.081,.016)*veil*(1.-rim);
 ALPHA=.42+.09*scan+.19*rim;
}
