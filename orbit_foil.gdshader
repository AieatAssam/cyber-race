shader_type spatial;
#include "res://coverage.gdshaderinc"
uniform vec4 tint : source_color;
uniform vec4 accent : source_color;
uniform int edition;
instance uniform float latch=0.;
instance uniform float flap=0.;
varying vec3 local;
void vertex(){
	local=VERTEX;
	if(UV.y>0.){
		float c=cos(flap), s=sin(flap);
		float arm=VERTEX.z-UV.y;
		VERTEX.y+=arm*s;
		VERTEX.z=UV.y+arm*c;
		NORMAL.yz=mat2(vec2(c,-s),vec2(s,c))*NORMAL.yz;
	}
}
// Each loft face carries a finish index. Lighting follows the bevels even
// when the wings rotate out of the shadow of the body.
void fragment(){
	float id=UV.x;
	float edge=pow(1.-abs(dot(normalize(NORMAL),VIEW)),3.);
	vec3 ceramic=mix(tint.rgb,accent.rgb,edge*.19);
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
	float seam=abs(z-.48*x+.11*float(edition));
	float trim=(1.-smoothstep(.014,.028+fwidth(seam),seam))*step(id,.5);
	base=mix(base,accent.rgb,trim);
	ALBEDO=base;
	METALLIC=id<.5?.80:.71;
	ROUGHNESS=id<.5?.21:.29;
	CLEARCOAT=.82;
	CLEARCOAT_ROUGHNESS=.09;
	EMISSION=base*.13+edge*vec3(.038,.094,.155);
	EMISSION+=accent.rgb*(.32*bank*band((z-.72)*5.,.11)+trim*.64);
	if(id>2.5){
		ALBEDO=vec3(.015);
		EMISSION=id<3.5?accent.rgb*1.75:(id<4.5?accent.rgb*2.3:mix(accent.rgb,vec3(1.),.45)*2.);
	}
	EMISSION+=accent.rgb*latch*exp(-abs(x-2.2*(1.-latch))*6.)*1.9;
}
