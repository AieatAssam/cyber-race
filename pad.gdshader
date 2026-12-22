shader_type spatial;
// Boost pad: additive hologram. Deck draws forward-scrolling chevrons and edge glow,
// rails draw rising scanlines. COLOR.r rail flag, COLOR.g pad index/255, COLOR.b rail height.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 col_a : source_color = vec3(.05,.95,1.);
uniform vec3 col_b : source_color = vec3(1.,.12,.78);
uniform vec2 hit = vec2(-1.,0.);
uniform float energy = 6.;
float h21(vec2 p){ return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
uniform float motion = 1.;
uniform float reaction = 1.;
void fragment(){
	float idx = round(COLOR.g*255.);
	float flash = abs(idx-hit.x) < .5 ? hit.y*reaction : 0.;
	float s = UV.y;
	float ends = smoothstep(0.,1.5,s)*smoothstep(34.,32.5,s);
	float pulse = .75+.25*sin(TIME*5.-s*.35);
	vec3 c;
	if (abs(COLOR.r-.75) < .1) {
		// A pair of travelling charges converges at the crown. When collected,
		// a second wave runs down the pad to the exit coil.
		float h = COLOR.b;
		float arc = abs(UV.x-.5)*2.;
		float phase = fract(arc+TIME*.68*motion-s*.012);
		float width = min(.24,fwidth(UV.x)*8.);
		float seam = abs(fract(UV.x*16.)-.5);
		float plate = 1.-smoothstep(.39-width,.46+width,seam);
		float core = 1.-smoothstep(.04,.18,abs(h-.23));
		float rim = smoothstep(.76,.93,h);
		float charge = smoothstep(.66,.98,phase)*plate;
		float wave = max(0.,1.-abs((1.-flash)*3.-s/34.)*2.)*reaction;
		c = mix(col_a,col_b,arc)*(.08+plate*.17+rim*.48);
		c += col_a*(core*1.65+charge*.83)+col_b*wave;
		ends = smoothstep(2.,7.,length(VERTEX));
		flash = 0.;
	} else if (abs(COLOR.r-.5) < .1) {
		// Gate: two forward chevrons climbing the hologram, framed, with scanlines.
		float h = COLOR.b, ax = abs(UV.x);
		float frame = max(smoothstep(.9,.97,ax), smoothstep(.06,0.,h)*.6);
		float ph = fract(h*1.6 + ax*.9 - TIME*1.4);
		float chev = smoothstep(.0,.04,ph)*smoothstep(.38,.3,ph)*(1.-smoothstep(.75,.95,ax));
		float scan = .6+.4*step(.5,fract(h*28.-TIME*3.));
		c = (col_a*chev*2.6 + mix(col_b,col_a,h)*frame*2.2 + col_a*.06)*scan*(1.-.45*h)*pulse;
		// Fade out as the chase camera passes through it.
		ends = smoothstep(5.,16.,length(VERTEX));
		flash = 0.;
	} else if (COLOR.r < .5) {
		float ax = abs(UV.x);
		// Chevrons pointing along +s, scrolling forward.
		float ph = fract((s + ax*3.2)/4.2 - TIME*2.2);
		float chev = smoothstep(.0,.04,ph)*smoothstep(.28,.20,ph);
		float edge = smoothstep(.82,.98,ax);
		// Glints are round and soft: a whole lit cell showed as a grey square under the car.
		vec2 cell = vec2(UV.x*6., s*1.5);
		float spark = step(.985, h21(floor(cell) + floor(TIME*10.)))*pow(max(0.,1.-2.*length(fract(cell)-.5)),3.);
		float grid = .12*smoothstep(.9,1.,abs(sin(s*3.14159)))*(1.-ax);
		c = col_a*(chev*1.6*(1.-.35*ax) + .045 + grid) + mix(col_a,col_b,.5+.5*sin(s*.4-TIME*3.))*edge*1.8 + vec3(1.)*spark*.8;
		c *= pulse;
	} else {
		float h = COLOR.b;
		float scan = smoothstep(.55,1.,fract(h*5.-TIME*1.6-s*.08));
		float shimmer = .6+.4*sin(s*1.7+TIME*9.+UV.x*2.);
		c = mix(col_b,col_a,h)*(1.-h)*(.5+1.1*scan)*shimmer*pulse;
		c += col_a*smoothstep(.1,0.,h)*1.5;
	}
	// Collected: a bright front runs down the pad ahead of the car; the deck itself never fills in.
	float front = exp(-pow((s/34.-(1.-flash)*1.3)*16.,2.));
	c += (col_a+vec3(.25))*flash*(.02+.3*front);
	// Full energy reads from far down the road; under the car it would bloom out.
	float near = abs(COLOR.r-.5) < .1 ? 1. : mix(.09, 1., smoothstep(12., 60., length(VERTEX)));
	ALBEDO = c*ends*energy*near;
}
