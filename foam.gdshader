shader_type spatial;
render_mode blend_mix,depth_draw_never,cull_disabled;
// Plunge-pool foam: white churn thickest at the impact edge (UV.y=0), ripples running outward.
uniform sampler2D noise_tex:repeat_enable,filter_linear_mipmap;
float h(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+1.),f.x),f.y);}
void fragment(){
 vec2 uv=UV;
 float d=uv.y;
 float churn=vn(uv*vec2(14.,10.)+vec2(0.,-TIME*1.6))*.6+vn(uv*vec2(31.,25.)+vec2(TIME*.7,-TIME*2.4))*.4;
 float rip=.5+.5*sin(d*48.-TIME*5.+churn*3.);
 float foam=smoothstep(.85,.0,d)*smoothstep(.25,.75,churn+.25*rip*(1.-d));
 float edge=smoothstep(.5,.35,abs(uv.x-.5))*smoothstep(1.,.75,d);
 ALBEDO=mix(vec3(.18,.32,.34),vec3(.95,.97,1.),foam);
 ROUGHNESS=mix(.08,.9,foam);
 ALPHA=edge*mix(.55,.97,foam);
}
