shader_type spatial;
render_mode cull_disabled;
instance uniform vec4 tint : source_color = vec4(1.);
instance uniform float phase = 0.;
instance uniform float spin = 0.;
instance uniform float drift = 0.;
varying float beat;
void vertex(){
	float t = TIME + phase;
	float a = spin*t;
	mat2 turn = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	VERTEX.xy = turn*VERTEX.xy;
	NORMAL.xy = turn*NORMAL.xy;
	VERTEX.y += drift*sin(t*.64);
	VERTEX.x += UV2.x*sin(t*1.8+VERTEX.y*.55);
	beat = .5+.5*cos(UV.y*12.-t*2.4+UV2.y);
}
void fragment(){
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = n;
	float rim = pow(1.-clamp(dot(n,VIEW),0.,1.),3.);
	float edge = smoothstep(.39,.5,abs(UV.x-.5));
	float vein = 1.-smoothstep(.0,.045,abs(UV.x-.5));
	vec3 base = mix(COLOR.rgb,tint.rgb,COLOR.a*.75);
	ALBEDO = base;
	METALLIC = .72*(1.-COLOR.a);
	ROUGHNESS = .28;
	float light = COLOR.a*(.28+rim+edge*1.65+vein*.7+pow(beat,5.)*1.5);
	EMISSION = tint.rgb*light + COLOR.rgb*(.085+light*.32);
}
