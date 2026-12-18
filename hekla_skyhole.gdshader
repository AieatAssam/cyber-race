shader_type spatial;
render_mode unshaded,cull_disabled,fog_disabled,shadows_disabled;
// The mouth of the vent seen from far down the shaft: a disc of polar night with stars and
// aurora, ragged at the rim, the one cold thing in the frame.
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
void fragment(){
 vec2 c=UV*2.-1.;
 float a=atan(c.y,c.x);
 float r=length(c)/(.82+.14*vn(vec2(a*2.5,1.))+.05*vn(vec2(a*9.,4.)));
 float w=vn(c*1.6+vec2(TIME*.05,0.))*2.4;
 float band=abs(fract((c.y+w)*.9)-.5);
 float cur=(smoothstep(.12,.0,band)+.3*smoothstep(.3,.0,band))*(.4+.6*vn(vec2(c.x*14.+w*4.,TIME*.3)));
 vec3 col=vec3(.03,.09,.2)+vec3(.12,1.,.5)*cur*3.2+vec3(.5,.2,.8)*cur*smoothstep(.2,.9,c.y)*.6;
 col+=vec3(1.)*step(.992,h21(floor(c*60.)))*1.5;
 // Furnace light licking the rim.
 col+=vec3(1.,.35,.06)*smoothstep(.7,1.,r)*1.2;
 ALBEDO=col;
 ALPHA=smoothstep(1.,.9,r);
}
