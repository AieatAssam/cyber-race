// A diffused LED tube: hot, nearly white along the middle, saturated and dimmer where the
// diffuser curves away. `core` is 1 on the centre line and 0 at the edge.
vec3 tube(vec3 tint,float power,float core){
	float peak=max(tint.r,max(tint.g,tint.b));
	return mix(tint,vec3(peak),.42*core*core)*power*mix(.42,1.45,core*core*(3.-2.*core));
}
