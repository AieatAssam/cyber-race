shader_type spatial;
render_mode unshaded,cull_disabled,blend_add,depth_draw_never;
uniform float line_hint;
#include "res://coverage.gdshaderinc"
void fragment(){
	float x=abs(UV.x), s=UV.y;
	float rim=1.-smoothstep(.0,.19,abs(x-10.3));
	float dotted=band(s/14.,.42)*(1.-smoothstep(.025,.10,abs(x-3.48)));
	float cue=band((s+x)/22.,.09)*(1.-smoothstep(.25,.6,x))*line_hint;
	float edge=pow(min(1.,x/11.),12.);
	ALBEDO=vec3(.07,.65,1.)*(rim*1.6+dotted*.65+edge*.36)+vec3(.19,1.,.59)*cue;
	ALPHA=(1.-smoothstep(145.,510.,length(VERTEX)))*smoothstep(3150.,3240.,s);
}
