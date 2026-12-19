shader_type spatial;
#include "res://coverage.gdshaderinc"
// Filter the busbars and wafer gaps as the panel recedes.
void fragment(){
	vec2 p=UV*vec2(8.,20.);
	float bars=max(band(p.x,.055),band(p.y,.044));
	float seam=max(band(p.x*.25,.036),band(p.y*.2,.016));
	float incidence=1.-abs(dot(NORMAL,VIEW));
	float sweep=.5+.5*cos(6.*incidence+UV.y*3.+UV.x*1.5);
	vec3 glass=mix(vec3(.014,.026,.106),vec3(.028,.156,.39),sweep);
	glass+=vec3(.16,.046,.12)*incidence;
	ALBEDO=mix(glass,vec3(.35,.49,.7),bars*.52);
	ALBEDO=mix(ALBEDO,vec3(.78,.43,.115),seam);
	EMISSION=glass*.28+vec3(.55,.24,.041)*seam;
	ROUGHNESS=.22;
	METALLIC=.48;
	CLEARCOAT=.8;
}
