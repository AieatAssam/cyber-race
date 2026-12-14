// Siblings use one world-space bounds centre and complementary screen masks.
// 1..3 = tower levels, 4..5 = near and far rail.
instance uniform vec4 lod_cell : instance_index(0) = vec4(0.);
bool lod_hidden(vec2 pixel, vec3 eye){
 if(lod_cell.w<.5) return false;
 float dist=distance(eye,lod_cell.xyz);
 float noise=fract(52.982*fract(dot(floor(pixel),vec2(.06711056,.00583715))));
 float first=smoothstep(116.,157.,dist), second=smoothstep(254.,314.,dist);
 if(lod_cell.w>3.5) return (noise<smoothstep(164.,216.,dist))==(lod_cell.w<4.5);
 if(lod_cell.w<1.5) return noise<first;
 if(lod_cell.w<2.5) return noise>=first || noise<second;
 return noise>=second;
}
