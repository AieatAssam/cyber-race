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
	float z=local.z-.42*abs(x-.74);
	float cover=edge_aa(.56,x)*edge_aa(x,.92)*edge_aa(.225,local.y);
	float bank=cover*edge_aa(.72,z)*edge_aa(z,1.6);
	float vents=band((z-.72)*5.,.55)*bank;
	base=mix(base,graphite,vents);
	ALBEDO=base;
	METALLIC=id<.5?.44:.71;
	ROUGHNESS=id<.5?.21:.29;
	CLEARCOAT=.82;
	CLEARCOAT_ROUGHNESS=.09;
	EMISSION=base*.13+edge*vec3(.038,.094,.155);
	EMISSION+=vec3(.006,.12,.16)*bank*band((z-.72)*5.,.11);
	if(id>2.5){
		ALBEDO=vec3(.015);
		EMISSION=id<3.5?vec3(.014,.38,.58):(id<4.5?vec3(2.1,.028,.015):vec3(.58,1.56,2.));
	}
}
