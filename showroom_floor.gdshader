shader_type spatial;
render_mode unshaded;
uniform vec4 accent:source_color;
varying vec2 p;
void vertex(){p=VERTEX.xz;}
void fragment(){
 float r=length(p);
 float aa=max(.001,fwidth(r));
 float az=atan(p.x,p.y);
 float tick=1.-smoothstep(.06,.17,abs(fract(az*30.558)-.5));
 float ring=1.-smoothstep(.005,.012+aa,abs(r-3.29));
 float rail=1.-smoothstep(.012,.025+aa,abs(r-3.17));
 float occlusion=1.-smoothstep(.45,1.1,length(p*vec2(.58,.33)));
 vec3 c=mix(vec3(.021,.04,.071),vec3(.038,.094,.165),smoothstep(4.,26.,r));
 c+=vec3(.05,.082,.114)*(1.-smoothstep(2.98,3.14,r));
 c+=accent.rgb*(.115*exp(-abs(r-3.17)*5.)+rail*(.13+1.2*smoothstep(.54,.57,cos(az*4.))));
 c+=vec3(.2,.33,.48)*(ring*.39+tick*(1.-smoothstep(.03,.04+aa,abs(r-3.41))));
 float contact=length((abs(p)-vec2(1.09,1.48))*vec2(2.3,2.7));
 c*=1.-occlusion*.96;
 c*=.11+.89*smoothstep(.16,1.,contact);
 ALBEDO=c;
}
