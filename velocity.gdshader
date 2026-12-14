shader_type canvas_item;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float grain;
uniform float flares;
uniform float amount=0.0;
uniform float rain;
uniform float boost;
uniform float heat;
uniform float draft;
void fragment(){
 vec2 v=SCREEN_UV-vec2(.5,.46);
 float mask=smoothstep(.255,.625,length(v*vec2(1.25,.88)));
 vec2 step_uv=v*amount*mask*.006;
 vec2 uv=SCREEN_UV;
 vec2 plume=(abs(v)-vec2(.055,.254))*vec2(31.,14.);
 uv.x+=heat*.0025*exp(-dot(plume,plume))*sin(TIME*70.+uv.y*315.);
 vec3 col=textureLod(screen_texture,uv,0.).rgb;
 for(int i=1;i<=5;i++){
  col+=textureLod(screen_texture,uv-step_uv*float(i),0.).rgb;
 }
 col/=6.;
 col.r=mix(col.r,texture(screen_texture,uv+v*.0025).r,boost*mask);
 col.b=mix(col.b,texture(screen_texture,uv-v*.0025).b,boost*mask);
 vec2 p=vec2(atan(v.y,v.x),length(v)-TIME*.71)*vec2(93.,12.);
 float streak=step(.972,fract(sin(dot(floor(p),vec2(41.,13.)))*4432.))*smoothstep(.38,.5,fract(p.x))*(1.-smoothstep(.5,.62,fract(p.x)))*sin(fract(p.y)*3.14);
 col+=vec3(.37,.64,.92)*streak*mask*(.035*rain+.48*boost+.08*draft);
 col+=grain*.028*(fract(sin(dot(FRAGCOORD.xy+TIME,vec2(12.9898,78.233)))*43758.54)-.5);
 if(flares>.0){
  vec3 hot=max(texture(screen_texture,vec2(.5)-v*.72).rgb-vec3(.79),vec3(0.));
  col+=hot.bgr*.23+max(col-.82,vec3(0.))*.16;
 }
 COLOR=vec4(col*(1.-mask*.24*boost),1.);
}
