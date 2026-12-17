shader_type canvas_item;
// Tileable animated caustics (two layers, chromatic), rendered into a SubViewport that a
// Decal projects down onto everything under the camera: road, tube ribs, seabed, cars.
uniform float cells=24.;
uniform vec2 drift=vec2(0.);
uniform float phase=23.;
float layer(vec2 uv,float t){
 vec2 p=mod(uv*6.28318,6.28318)-250.;
 vec2 i=p; float c=1.;
 for(int n=0;n<4;n++){
  float tt=t*(1.-(3.5/float(n+1)));
  i=p+vec2(cos(tt-i.x)+sin(tt+i.y),sin(tt-i.y)+cos(tt+i.x));
  c+=1./length(vec2(p.x/(sin(i.x+tt)/.005),p.y/(cos(i.y+tt)/.005)));
 }
 c/=4.;
 c=1.17-pow(c,1.4);
 return clamp(pow(abs(c),4.5),0.,2.);
}
void fragment(){
 vec2 u=fract(UV*cells+drift);
 // Chromatic split on the main layer, a finer second layer at twice the frequency.
 vec3 a=vec3(layer(u+vec2(.003),phase),layer(u,phase),layer(u-vec2(.003),phase));
 float b=layer(fract(UV*cells*2.+drift*2.+.37),phase*1.3+5.);
 COLOR=vec4(max(a*.75+b*.3-vec3(.18),vec3(0.))*1.4,1.);
}
