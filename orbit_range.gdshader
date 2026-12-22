shader_type spatial;
render_mode unshaded,fog_disabled,shadows_disabled;
// The mountains round the launch site (tools/orbit_range.py). The baked map carries the slope at a few metres,
// the sunlight that gets past the other mountains and the openness to the sky; the rock scan adds the rest close by.
#include "res://far_depth.gdshaderinc"
uniform sampler2D ground:filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D rock:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D rock_normal:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D scree:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D grain:filter_linear_mipmap,repeat_enable;
uniform float haze=.00036;
const vec3 SUN=vec3(-.4557,.4937,-.7405);
varying vec3 at;
void vertex(){
	at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	POSITION=far_clip(PROJECTION_MATRIX,(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz,0.);
}
void fragment(){
	if(at.y<-4.) discard;
	vec4 m=texture(ground,UV);
	vec3 n=vec3(m.r*2.-1.,0.,m.g*2.-1.);
	n.y=sqrt(max(.02,1.-dot(n.xz,n.xz)));
	vec3 ray=at-CAMERA_POSITION_WORLD;
	float dist=length(ray);
	vec3 d=ray/dist;
	// Rock is laid on from the side it faces, so beds and cracks run level round a face instead of smearing down it.
	float turn=smoothstep(.42,.58,abs(n.x)/(abs(n.x)+abs(n.z)+1e-4));
	vec2 side=mix(vec2(at.x,-at.y),vec2(at.z,-at.y),step(.5,turn))+vec2(0.,(at.x+at.z)*.06);
	vec4 bulk=vec4(texture(rock,side/150.).rgb,1.);
	vec3 close=texture(rock,side/31.).rgb;
	float mottle=texture(grain,at.xz/620.).r;
	float fine=texture(grain,at.xz/47.).r;
	vec3 stones=texture(scree,at.xz/17.).rgb;
	// Cliffs stand bare; below about 38 degrees rubble lies on the slope, reaching up the gullies.
	float bare=smoothstep(.86,.70,n.y+(fine-.5)*.16+(bulk.g-.24)*.3-(m.a-.6)*.10);
	float bed=sin((at.y+.07*at.x-.05*at.z)*.137+mottle*5.);
	vec3 stone=mix(vec3(.205,.165,.135),vec3(.36,.295,.235),smoothstep(-.5,.8,bed+(mottle-.5)*2.4));
	stone*=(.1+3.7*bulk.g)*(.25+3.1*close.g);
	vec3 rubble=mix(vec3(.33,.275,.215),vec3(.245,.215,.175),smoothstep(.35,.7,mottle))*(.55+2.1*stones.g)*(.86+.3*fine);
	// Dry scrub where the ground flattens near the shore.
	rubble=mix(rubble,vec3(.13,.13,.085)*(.6+.9*fine),smoothstep(.90,.985,n.y)*smoothstep(.42,.62,fine+.3*(mottle-.5))*smoothstep(420.,120.,at.y)*.75);
	vec3 col=mix(rubble,stone,bare);
	vec3 bump=texture(rock_normal,side/31.).xyz*2.-1.;
	vec3 along=normalize(vec3(n.z,0.,-n.x)+vec3(1e-4));
	n=normalize(n+(along*bump.x+cross(n,along)*bump.y)*mix(.2,1.15,bare)*(1.-smoothstep(900.,2600.,dist)));
	float lit=max(0.,dot(n,SUN))*m.b;
	vec3 light=vec3(2.35,1.72,1.18)*lit+mix(vec3(.17,.14,.12),vec3(.30,.39,.56),.5+.5*n.y)*m.a*(1.-.35*bare);
	col*=light;
	// Air: blue-grey away from the sun, gold towards it, thinner with height. Far ranges step back in tone and never quite go.
	float glare=max(0.,dot(d,normalize(vec3(-.46,.19,-.87))));
	vec3 air=mix(vec3(.40,.40,.52),vec3(1.12,.60,.36),.16+.84*pow(glare,3.));
	float deep=dist*haze*mix(1.,.55,smoothstep(0.,900.,at.y));
	col=mix(col,air,1.-exp(-deep));
	ALBEDO=col;
}
