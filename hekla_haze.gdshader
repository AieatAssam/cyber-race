shader_type canvas_item;
// Camera-side heat: shimmer rising off the lava (heat), the shock of the breakthrough
// (blast: a radial ripple racing outward, a white steam flash, condensation that clears),
// and soot closing in at the frame edge inside the eruption column (ash).
uniform sampler2D screen:hint_screen_texture,filter_linear;
uniform float heat=0.;
uniform float blast=0.;
uniform float ash=0.;
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
uniform float optics=1.;
void fragment(){
 vec2 uv=SCREEN_UV;
 float asp=SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x;
 // Shimmer: strongest low in the frame and toward the distance, rising.
 float band=smoothstep(.2,.75,uv.y)*(1.-smoothstep(.8,1.,uv.y)*.6);
 vec2 n=vec2(vn(vec2(uv.x*40.,uv.y*26.+TIME*3.))-.5,vn(vec2(uv.x*31.+4.,uv.y*22.+TIME*2.4))-.5);
 vec2 o=n*(.0035*heat*band+.02*blast);
 vec2 c=(uv-vec2(.5,.55))*vec2(1./asp,1.);
 float r=length(c);
 float wave=sin((r-(1.-blast)*1.4)*26.)*exp(-pow((r-(1.-blast)*1.4)*4.,2.));
 o+=normalize(c+1e-4)*wave*.035*blast*vec2(asp,1.);
 o*=optics;
 vec3 col=texture(screen,uv+o).rgb;
 col.r=texture(screen,uv+o*(1.+.6*blast)+vec2(.0015*blast*optics,0.)).r;
 float st=vn(uv*vec2(5./asp,5.)+vec2(0.,TIME*1.5))*.6+vn(uv*vec2(13./asp,13.)-vec2(TIME,0.))*.4;
 float veil=blast*blast*smoothstep(.15+.5*(1.-blast),.9,st+blast*.6);
 col=mix(col,vec3(1.,.9,.78),clamp(veil,0.,1.)*.2);
 float vig=smoothstep(.35,.95,r+.25*vn(uv*9.+TIME*.7));
 col*=1.-ash*vig*.85;
 col+=vec3(1.,.3,.05)*ash*vig*.05;
 COLOR=vec4(col,1.);
}
