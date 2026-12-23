shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
// Spokes and fan blades smeared into rings. The disc turns with its wheel, so the soft lobes crawl.
instance uniform float blur = 0.;
instance uniform float vane = 0.; // 0 wheel cover, 1 turbine
varying vec2 at;
void vertex() { at = VERTEX.xz; }
void fragment() {
	float r = length(at);
	float a = atan(at.y, at.x);
	float fine = 1. - smoothstep(.002, .012, fwidth(r));
	float ring = .5 + .5*sin(r*mix(210., 330., vane) + 2.*sin(r*57.))*fine;
	float lobe = .5 + .5*cos(3.*a + r*9.);
	ALBEDO = mix(vec3(.05,.065,.075), vec3(.30,.37,.41), ring*.45 + lobe*.22)*mix(1., .2, vane);
	METALLIC = mix(.75, .2, vane);
	ROUGHNESS = mix(.34, .85, vane);
	SPECULAR = mix(.5, .1, vane);
	float edge = smoothstep(.075, .115, r)*(1. - smoothstep(.255, .28, r));
	ALPHA = blur*edge*mix(.86, .3 + .25*lobe, vane);
}
