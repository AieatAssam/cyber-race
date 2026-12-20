shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float clock_s;
uniform float motion;
uniform float pulse;

void fragment(){
 float x=abs(UV.x),z=UV.y;
 float rank=COLOR.a;
 float t=clock_s*motion;
 float go=1.-smoothstep(0.,.08,clock_s);
 float cue=1.-smoothstep(.0,.24,abs(t-(1.+rank*1.65)));
 vec3 hue=mix(COLOR.rgb,vec3(.35,1.,.07),go);
 float beam=1.-smoothstep(.04,.48,abs(z-6.*(fract(t*.68+rank)-.5)));
 // Soft spill under the wheel arches, feathered to zero inside the decal.
 float spill=exp(-5.*pow(abs(x-.95),2.))*(1.-smoothstep(1.45,2.85,abs(z)));
 // A pair of swept paint strokes outside each wheel. Leave both ends open.
 float wheel=abs(z)-1.72;
 float slash=abs(x-1.46+.19*wheel);
 float paint=1.-smoothstep(.026,.055,slash);
 paint+=.55*(1.-smoothstep(.014,.038,abs(x-1.61+.19*wheel)));
 paint*=1.-smoothstep(.34,.40,abs(wheel));
 float output_light=.13*spill+paint*(.68+.6*beam);
 ALBEDO=hue*(1.52+pulse*(cue*1.8+go));
 ALPHA=min(output_light,1.)*smoothstep(-.75,-.12,clock_s);
}
