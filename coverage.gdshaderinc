// Box-filter a repeating band [0,duty) across the pixel footprint.
// Integrate across cell boundaries so even subpixel bands retain their energy.
float band_area(float p,float duty){
 return floor(p)*duty+min(fract(p),duty);
}
float band(float p,float duty){
 float w=max(fwidth(p),.0001);
 float v=(band_area(p+.5*w,duty)-band_area(p-.5*w,duty))/w;
 return mix(clamp(v,0.,1.),duty,smoothstep(.21,.57,w));
}
float edge_aa(float threshold,float p){
 float w=max(fwidth(p-threshold)*.65,.0001);
 return smoothstep(threshold-w,threshold+w,p);
}
float slope_roughness(vec2 slope,float base){
 vec2 spread=fwidth(slope);
 return sqrt(min(1.,base*base+min(.14,dot(spread,spread)*.5)));
}
