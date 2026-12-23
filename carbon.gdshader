shader_type spatial;
// Lacquered 2x2 twill. Each tow leans its highlight along its own direction.
varying vec3 at;
varying vec3 facing;
void vertex() {
	at = VERTEX;
	facing = NORMAL;
}
void fragment() {
	vec3 n = abs(facing);
	vec2 uv = (n.y > max(n.x, n.z) ? at.xz : (n.x > n.z ? at.zy : at.xy))*110.;
	vec2 cell = floor(uv);
	float seen = 1. - smoothstep(.2, .7, max(length(dFdx(uv)), length(dFdy(uv))));
	float warp = step(2., mod(cell.x + cell.y, 4.));
	vec2 f = fract(uv) - .5;
	float round_tow = 1. - 1.6*(warp > .5 ? f.x*f.x : f.y*f.y);
	ALBEDO = mix(vec3(.018,.024,.031), mix(vec3(.011,.014,.018), vec3(.030,.036,.043), warp)*round_tow, seen);
	METALLIC = .55;
	ROUGHNESS = mix(.34, mix(.44, .28, warp), seen);
	CLEARCOAT = .9;
	CLEARCOAT_ROUGHNESS = .06;
}
