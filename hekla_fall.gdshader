shader_type spatial;
render_mode cull_disabled;
// Lava pouring over a lip. UV = metres across and along the run; UV2 = 0..1 across and down (kit pours have none).
// Channels part and rejoin down the drop, dark rafts of skin tear and stretch as they gather speed.
uniform bool sheet=true;
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
void fragment(){
 // Features ride on the time since they left the lip, so they lengthen on the way down.
 float phase=sqrt(max(UV.y,0.)*.42)-TIME*1.15;
 float down=sheet?UV2.y:.2;
 float u=UV.x+(vn(vec2(UV.x*.16,UV.y*.05))-.5)*3.4;
 float lane=vn(vec2(u*.40,UV.y*.011));
 float lip=sheet?min(UV2.x,1.-UV2.x)*2.:.5;
 float cover=lip*1.7+(lane-.5)*2.2*smoothstep(.04,.6,down)+(vn(vec2(u*1.5,phase*1.6))-.5)*.8-.30*down;
 cover-=(1.-smoothstep(0.,.06,down))*.45*vn(vec2(UV.x*.55,3.)); // the lip lets it go in several streams
 if(sheet&&cover<.3) discard;
 float core=smoothstep(.30,1.25,cover);
 float flow=vn(vec2(u*.75,phase*2.1))*.6+vn(vec2(u*2.2,phase*5.3))*.4;
 float raft=smoothstep(.56,.70,vn(vec2(u*.6+9.,phase*1.4))*.62+vn(vec2(u*1.8,phase*3.7))*.38+.10*down-.10*core);
 float hot=mix(.12,.92,smoothstep(0.,.55,core))*(.66+.56*flow)-.14*down;
 hot=clamp(mix(hot,.17+.12*flow,raft*.85),0.,1.);
 ALBEDO=vec3(.02);
 ROUGHNESS=.8;
 // Black-body colours, as hekla_lava.
 EMISSION=vec3(5.5*pow(hot,1.6),3.6*pow(hot,3.8),1.1*pow(hot,8.));
}
