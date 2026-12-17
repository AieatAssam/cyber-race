shader_type spatial;
render_mode blend_add,unshaded,cull_disabled,depth_draw_never;
// Atmosphere-retention membrane: hex lattice, interference bands, a slow ripple,
// a bright rim against the frame and a flash ring where the car punches through.
uniform vec3 tint:source_color=vec3(.25,.75,1.);
uniform float flash=0.;
uniform vec2 hit=vec2(0.,1.2);
uniform float size_x=16.5;
uniform float size_y=15.8;
varying vec2 lp;
void vertex(){lp=VERTEX.xy;}
float hexd(vec2 p){
 p*=vec2(1.,1.1547);
 p.x+=mod(floor(p.y),2.)*.5;
 vec2 f=fract(p)-.5;
 return max(abs(f.x),abs(f.y)*.866+abs(f.x)*.5);
}
void fragment(){
 float t=TIME;
 vec2 q=lp/vec2(size_x,size_y);
 float edge=length(vec2(q.x,max(q.y,0.)));
 float rim=smoothstep(.86,1.,edge)+smoothstep(.1,0.,lp.y)*.6;
 float rip=sin(length(lp-hit)*1.3-t*3.)*.5+.5;
 float hx=smoothstep(.43,.5,hexd(lp*.55+vec2(0.,t*.15)));
 float bands=pow(sin(lp.y*.6+sin(lp.x*.21+t*.7)*2.+t*.9)*.5+.5,6.);
 float d=length(lp-hit);
 // A crisp expanding ring and a faint core: the camera sits right behind the hit point, so a broad fill blows out the frame.
 float ring=flash*(smoothstep(1.4,0.,abs(d-(1.-flash)*22.))*.9+smoothstep(5.,0.,d)*.22);
 float a=.015+hx*(.025+.035*rip)+bands*.04+rim*.4+ring;
 vec3 col=mix(tint,vec3(.8,.95,1.),bands*.5+ring*.6);
 ALBEDO=col*a*1.2;
}
