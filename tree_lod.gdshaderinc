// The instance origin stays fixed across all three versions of a tree.
// Adjacent meshes use opposite sides of the same screen-door pattern.
instance uniform vec4 tree_ranges : instance_index(1) = vec4(0.);
varying flat vec2 tree_coverage;
vec2 tree_band(vec3 root, vec3 eye){
	if(tree_ranges.w == 0.) return vec2(0.,1.);
	float d=distance(root,eye);
	float enter=tree_ranges.y>0.?smoothstep(tree_ranges.x,tree_ranges.y,d):1.;
	float leave=smoothstep(tree_ranges.z,tree_ranges.w,d);
	return vec2(leave,enter);
}
bool hidden_tree_pixel(vec2 pixel){
	float threshold=fract(52.982*fract(dot(floor(pixel),vec2(.06711056,.00583715))));
	return threshold<tree_coverage.x || threshold>=tree_coverage.y;
}
// Wind for bark, leaves and impostors alike, in world metres. rise = height above the root,
// limb = UV2 from flora.py: reach along the main limb (1 = 6 m out) and that limb's phase.
vec3 tree_sway(vec3 root, float rise, vec2 limb){
	float gust=.65+.35*sin(TIME*.5+root.x*.013+root.z*.021);
	float lean=rise*rise*.00005*(sin(TIME*.8+root.x*.07+root.z*.05)+.8)*gust;
	float a=TIME*(1.1+.8*limb.y)+limb.y*6.283+root.x*.11;
	return vec3(lean*.8,0.,lean*.6)+vec3(.09*sin(a*.7),.15*sin(a)+.05*sin(a*2.3+limb.x*3.),.07*sin(a*.7+1.))*limb.x*gust;
}
// No two trees share a green: young and sunny, old and blue, dusty or fresh. Same for every LOD.
vec3 tree_tone(vec3 root){
	float a=fract(sin(dot(floor(root.xz*4.),vec2(12.9898,78.233)))*43758.5453), b=fract(a*57.31);
	return mix(vec3(.84,.92,.98),vec3(1.12,1.05,.86),a)*mix(.8,1.16,b);
}
// Sun on foliage: a soft front, and light carried through the crown when looking towards it.
// skin = how exposed the leaf is (1 on the crown's outside).
vec3 leaf_light(vec3 n, vec3 v, vec3 l, float vis, float skin){
	float nl=dot(n,l), through=max(-dot(v,l),0.);
	float back=(.3*clamp(.5-nl*.6,0.,1.)+.6*through*through*through)*skin*skin*mix(vis,1.,.12);
	return (max(nl*.82+.18,0.)*vis+back*vec3(.95,1.08,.5))/PI;
}
