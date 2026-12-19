shader_type spatial;
#include "res://coverage.gdshaderinc"
varying vec3 local;
void vertex(){
	local=VERTEX;
}
// Each loft face carries a finish index. Lighting follows the bevels even
// when the wings rotate out of the shadow of the body.
void fragment(){
	float id=UV.x;
	float edge=pow(1.-abs(dot(normalize(NORMAL),VIEW)),3.);
	vec3 ceramic=vec3(.72,.81,.92);
	vec3 graphite=vec3(.012,.022,.046);
	vec3 titanium=vec3(.16,.23,.33);
	vec3 base=id<.5?ceramic:(id<1.5?graphite:titanium);
	// Recessed gills follow the duct surface instead of intersecting it.
	float x=abs(local.x);
	float z=local.z-.42*abs(x-1.46);
	float cover=edge_aa(1.25,x)*edge_aa(x,1.69)*edge_aa(.32,local.y);
	float bank=cover*edge_aa(.98,z)*edge_aa(z,1.96);
	float vents=band((z-.98)*5.,.55)*bank;
	base=mix(base,graphite,vents);
	ALBEDO=base;
	METALLIC=id<.5?.44:.71;
	ROUGHNESS=id<.5?.21:.29;
	CLEARCOAT=.82;
	CLEARCOAT_ROUGHNESS=.09;
	EMISSION=base*.13+edge*vec3(.038,.094,.155);
	EMISSION+=vec3(.012,.6,.87)*bank*band((z-.98)*5.,.11);
	if(id>2.5){
		ALBEDO=vec3(.015);
		EMISSION=id<3.5?vec3(.02,2.35,3.8):(id<4.5?vec3(3.3,.06,.032):vec3(.95,3.3,4.));
	}
}
