shader_type spatial;
// Panel seams and painted service bands in object space. Use unscaled mesh
// coordinates so the finish follows every instanced piece of the wreckage.
uniform vec4 paint:source_color;
uniform sampler2D finish:filter_linear_mipmap,repeat_enable;
varying vec2 metres;
void vertex(){
	metres=UV*vec2(length(MODEL_MATRIX[0].xyz)*2.,length(MODEL_MATRIX[1].xyz));
}
void fragment(){
	vec2 p=metres*vec2(.24,.33);
	vec2 grid=abs(fract(p)-.5);
	vec2 w=max(fwidth(p),vec2(.001));
	vec2 seam=smoothstep(vec2(.491)-w,vec2(.491)+w,grid)*(1.-smoothstep(vec2(.04),vec2(.32),w));
	vec4 panel=texture(finish,p*.26);
	float shade=fract(sin(dot(floor(p),vec2(9.31,81.09)))*8231.);
	shade=mix(shade,.5,smoothstep(.12,.55,max(w.x,w.y)));
	ALBEDO=paint.rgb*(.86+.14*shade)*(1.-max(seam.x,seam.y)*.5)*(.82+.3*panel.b);
	float rim=pow(1.-clamp(dot(VIEW,NORMAL),0.,1.),3.);
	EMISSION=paint.rgb*vec3(.08,.13,.2)*rim;
	METALLIC=.36;
	ROUGHNESS=.28+.19*panel.b;
	NORMAL_MAP=vec3(mix(vec2(.5),panel.xy,.26),1.);
}
