// Used by the orbit, moon and hekla skies.
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
// Round stars of a constant size on screen, one at most per cell of a cube face.
vec3 starfield(vec3 d){
	vec3 a=abs(d);
	float face=a.x>a.y&&a.x>a.z?0.:(a.y>a.z?1.:2.);
	vec3 q=face<.5?d.yzx:(face<1.5?d.zxy:d.xyz);
	vec2 p=q.xy/q.z*96.+(face*2.+step(0.,q.z))*311.;
	vec2 cell=floor(p);
	float h=h21(cell);
	vec2 at=vec2(h21(cell+7.3),h21(cell+19.1))*.7+.15;
	float px=max(length(fwidth(d))*96./max(abs(q.z),.5),.012);
	// Mostly faint pinpricks and a rare bright one: evenly bright stars read as snow.
	float mag=pow(h21(cell+41.7),16.);
	float disc=smoothstep(px*(.85+.9*mag),px*.15,length(fract(p)-at));
	vec3 tint=mix(vec3(1.,.79,.6),vec3(.7,.83,1.),h21(cell+3.9));
	// The Milky Way: more stars and a faint haze along one great circle.
	float band=dot(d,vec3(.32,.77,-.55))/.17;
	band=exp(-band*band);
	return tint*disc*step(mix(.8,.45,band),h)*(.03+.09*h+3.4*mag)+vec3(.011,.0105,.012)*band;
}
