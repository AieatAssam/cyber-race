shader_type spatial;
// Panel seams and painted service bands in object space. Use unscaled mesh
// coordinates so the finish follows every instanced piece of the wreckage.
uniform vec4 paint:source_color;
uniform sampler2D finish:filter_linear_mipmap,repeat_enable;
varying vec2 metres;
void vertex(){
	vec3 size=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	metres=UV*vec2(size.x*3.1416,size.y);
	if(UV2.x>.5){
		vec3 n=abs(NORMAL);
		metres=n.x>.5?UV*size.zy:(n.y>.5?UV*size.xz:UV*size.xy);
		VERTEX-=sign(VERTEX)*(1.-n)*min(vec3(.07)/max(size,vec3(.001)),vec3(.18));
	}
}
void fragment(){
	vec2 p=metres*vec2(.24,.33);
	vec2 grid=abs(fract(p)-.5);
	vec2 w=max(fwidth(p),vec2(.001));
	vec2 seam=smoothstep(vec2(.491)-w,vec2(.491)+w,grid)*(1.-smoothstep(vec2(.04),vec2(.32),w));
	vec4 panel=texture(finish,p*.26);
	float shade=fract(sin(dot(floor(p),vec2(9.31,81.09)))*8231.);
	shade=mix(shade,.5,smoothstep(.12,.55,max(w.x,w.y)));
	// Access plates inside each panel, and stains that run across the joints.
	vec2 q=metres*vec2(.96,.66);
	vec2 wq=max(fwidth(q),vec2(.001));
	vec2 fine=smoothstep(vec2(.488)-wq,vec2(.488)+wq,abs(fract(q)-.5))*(1.-smoothstep(vec2(.05),vec2(.4),wq));
	float plate=mix(fract(sin(dot(floor(q),vec2(41.7,17.3)))*917.),.5,smoothstep(.15,.6,max(wq.x,wq.y)));
	float stain=smoothstep(.45,.8,texture(finish,metres*.031).b);
	ALBEDO=paint.rgb*(.80+.14*shade+.12*plate)*(1.-max(seam.x,seam.y)*.5)*(1.-max(fine.x,fine.y)*.22)*mix(vec3(1.),vec3(.82,.76,.68),stain*.6)*(.9+.16*panel.b);
	float rim=pow(1.-clamp(dot(VIEW,NORMAL),0.,1.),3.);
	EMISSION=paint.rgb*vec3(.08,.13,.2)*rim;
	METALLIC=.36;
	ROUGHNESS=.30+.16*panel.b+.14*stain-.05*plate;
}
