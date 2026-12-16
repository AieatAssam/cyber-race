shader_type spatial;
// Opaque so SSR and the sky mirror in it. COLOR.r is baked depth (0 shore, 1 = 6 m).
uniform sampler2D ripples:repeat_enable,filter_linear_mipmap_anisotropic;
uniform vec3 deep:source_color=vec3(.010,.045,.06);
uniform vec3 shallow:source_color=vec3(.13,.20,.13);
uniform vec2 flow=vec2(.012,.008);
uniform float chop=.3;
varying vec3 wp;
void vertex(){wp=VERTEX;}
void fragment(){
 float dist=length(VERTEX);
 vec2 n1=texture(ripples,wp.xz*.05+TIME*flow).xy*2.-1.;
 vec2 n2=texture(ripples,wp.xz*.13-TIME*flow*1.7+.4).xy*2.-1.;
 vec2 n3=texture(ripples,wp.xz*.007+TIME*flow*.22).xy*2.-1.;
 // Wind lanes: ruffled water beside glassy water.
 float ruffle=smoothstep(-.2,.25,n3.x+n3.y*.6);
 vec2 nn=(n1+n2*.6)*chop*mix(.2,1.7,ruffle)*(1.-.85*smoothstep(50.,420.,dist))+n3*chop*.3;
 NORMAL=normalize((VIEW_MATRIX*vec4(normalize(vec3(nn.x,1.,nn.y)),0.)).xyz);
 float d=COLOR.r+.02*(n1.x+n2.y);
 vec3 body=mix(shallow,deep,smoothstep(0.,.55,d));
 float foam=smoothstep(.085,.02,d)*smoothstep(-.35,.4,n2.x+n1.y)*(1.-smoothstep(150.,400.,dist));
 foam=max(foam,COLOR.g*smoothstep(-.2,.5,n1.x+n2.y));
 ALBEDO=mix(body,vec3(.82,.88,.88),foam);
 ROUGHNESS=mix(mix(.02,.13,ruffle),.5,foam);
 SPECULAR=.6;
}
