shader_type spatial;
// Lunar terrain. COLOR = highland, rover tracks, crater rim/ejecta, mare basalt.
// Each set is sampled at a near and a far scale; slopes take the rocky regolith.
// No atmosphere: nothing fades with distance except texture detail.
uniform sampler2D regolith_fine_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D regolith_fine_n:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D regolith_tracks_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D regolith_tracks_n:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D regolith_rocky_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D regolith_rocky_n:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D mare_basalt_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D mare_basalt_n:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D highland_a:source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D highland_n:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D crater_n:hint_normal,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D macro:repeat_enable,filter_linear_mipmap;
uniform vec3 sun_dir=vec3(0.,1.,0.);
varying vec3 wp;
varying vec3 wn;
varying vec4 mixw;
void vertex(){wp=VERTEX;wn=NORMAL;mixw=COLOR;}
vec3 two(sampler2D t,vec2 uv,vec2 uv2,float far){return mix(texture(t,uv).rgb,texture(t,uv2).rgb,far);}
vec2 nxy(sampler2D t,vec2 uv){return texture(t,uv).xy*2.-1.;}
void fragment(){
 vec3 n=normalize(wn);
 float dist=length(VERTEX);
 float far=smoothstep(25.,160.,dist);
 float mv=texture(macro,wp.xz*.0016).r;
 float mv2=texture(macro,wp.xz*.011+.37).r;
 vec2 uv=wp.xz*.16;
 vec2 uv2=mat2(vec2(.8,.6),vec2(-.6,.8))*wp.xz*.021;
 // mare_basalt and regolith_rocky tile at half the scale of the others.
 vec3 fine=two(regolith_fine_a,uv,uv2,far);
 vec3 tracks=texture(regolith_tracks_a,vec2(wp.x,wp.z)*.12).rgb;
 vec3 rocky=two(regolith_rocky_a,uv*.5,uv2*.5,far);
 vec3 mare=two(mare_basalt_a,uv*.5,uv2*.5,far);
 vec3 high=two(highland_a,uv*.7,uv2*.7,far);
 float slope=1.-n.y;
 float wr=clamp(mixw.b+smoothstep(.22,.5,slope),0.,1.);
 vec3 col=mix(fine,mare,mixw.a*.85);
 col=mix(col,high,mixw.r);
 col=mix(col,rocky,wr*.8);
 col=mix(col,tracks,mixw.g*(1.-far));
 // Broad albedo variation: bright highland ejecta rays, dark mare patches.
 col*=.78+.42*mv+.16*(mv2-.5);
 col=mix(vec3(dot(col,vec3(.33))),col,.55);
 ALBEDO=col;
 vec2 d=nxy(regolith_fine_n,uv)*(1.-far)+nxy(regolith_fine_n,uv2)*far*.6;
 d=mix(d,nxy(regolith_rocky_n,uv*.5)*1.4,wr*.8);
 d=mix(d,nxy(mare_basalt_n,uv*.5),mixw.a*.6);
 d=mix(d,nxy(regolith_tracks_n,wp.xz*.12)*1.3,mixw.g*(1.-far));
 // Craters on every scale, down to pits a metre or two wide.
 vec2 pits=nxy(crater_n,mat2(vec2(.6,.8),vec2(-.8,.6))*wp.xz*.071+.6)*(1.-smoothstep(120.,320.,dist));
 d+=nxy(crater_n,wp.xz*.0042)*1.6+nxy(crater_n,wp.xz*.019+.3)*.8+pits*.7;
 ALBEDO*=1.-.5*min(length(pits),.6);
 vec3 t=normalize(cross(n,vec3(0.,0.,1.)));
 vec3 b=cross(t,n);
 vec3 pn=normalize(n+t*d.x*.55+b*d.y*.55);
 NORMAL=normalize((VIEW_MATRIX*vec4(pn,0.)).xyz);
 ROUGHNESS=.97;
 SPECULAR=.25;
}
// Regolith is strongly back-scattering (opposition surge): flatter than Lambert. Floodlights near the ground
// keep their raking falloff, which is what shows the relief in shadow.
void light(){
 float ndl=clamp(dot(NORMAL,LIGHT),0.,1.);
 float lommel=ndl/(ndl+max(dot(NORMAL,VIEW),.05))*2.;
 DIFFUSE_LIGHT+=mix(ndl,lommel,LIGHT_IS_DIRECTIONAL?.55:.08)*ATTENUATION*LIGHT_COLOR/PI;
}
