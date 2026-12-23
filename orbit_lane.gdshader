shader_type spatial;
render_mode unshaded,cull_disabled,blend_add,depth_draw_never;
uniform float line_hint;
#include "res://coverage.gdshaderinc"
void fragment(){
	float x=abs(UV.x), s=UV.y;
	// Each rail is a field coil in outline: two conductors, a crossed web between them and a charge running ahead of the car.
	float web=max(band(s/2.4+x*.9,.1),band(s/2.4-x*.9,.1))*smoothstep(9.75,9.8,x)*smoothstep(10.95,10.9,x);
	float rim=max(1.-smoothstep(.0,.06,abs(x-9.8)),1.-smoothstep(.0,.06,abs(x-10.9)))+web*.55;
	rim*=.75+2.2*exp(-24.*fract(s/90.-TIME*1.6));
	float dotted=band(s/14.,.42)*(1.-smoothstep(.025,.10,abs(x-3.48)));
	float cue=band((s+x)/22.,.09)*(1.-smoothstep(.25,.6,x))*line_hint;
	float edge=pow(min(1.,x/11.),12.);
	ALBEDO=vec3(.07,.65,1.)*(rim*1.6+dotted*.65+edge*.07)+vec3(.19,1.,.59)*cue;
	ALPHA=(1.-smoothstep(145.,510.,length(VERTEX)))*smoothstep(3150.,3240.,s);
}
