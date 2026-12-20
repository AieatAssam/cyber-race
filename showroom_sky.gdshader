shader_type sky;
void sky(){
 vec3 d=EYEDIR;
 vec3 horizon=vec3(.038,.094,.165);
 COLOR=mix(horizon,vec3(.003,.009,.026),smoothstep(.0,.31,abs(d.y)));
 if(AT_CUBEMAP_PASS){
  // Long strip lights read as uninterrupted ribbons on curved clearcoat.
  vec2 p=d.xz/max(.01,d.y);
  float strip=1.-smoothstep(.14,.21,abs(abs(p.x)-.67));
  float edge=1.-smoothstep(.06,.1,abs(abs(p.y)-1.48));
  COLOR+=step(.04,d.y)*(strip*vec3(4.,5.,6.)+edge*vec3(2.4,3.,4.));
  COLOR+=vec3(.42,.54,.71)*smoothstep(.16,.98,d.y);
 }
}
