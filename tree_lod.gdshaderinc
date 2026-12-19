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
