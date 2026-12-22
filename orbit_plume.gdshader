shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
// An exhaust plume spreading into thin air, lit by the sun against a dark sky: a hollow veil, thickest just inside
// its edge and feathered at the outline, with a hot core near the bells. UV.y runs from the bells to the open end.
uniform sampler2D grain:repeat_enable,filter_linear_mipmap;
uniform vec3 tint=vec3(.42,.66,1.);
uniform float core=0.;
instance uniform float burn=1.;
void fragment(){
	float v=UV.y;
	float edge=1.-abs(dot(normalize(NORMAL),VIEW));
	float n=texture(grain,vec2(UV.x,v*1.1-TIME*.5)).r;
	float facing=1.-edge;
	float veil=facing*facing*7.*exp(-facing*2.6)*(.72+.4*smoothstep(.3,.7,n));
	float shell=mix(veil*.40,pow(facing,1.6),core);
	float fade=smoothstep(0.,.02,v)*pow(1.-v,mix(3.2,2.4,core));
	ALBEDO=mix(tint,vec3(1.,.72,.42)*2.6,core+(1.-core)*exp(-v*16.))*shell*fade*mix(1.,.6+.8*n,core)*burn;
}
