shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// One shell of a cloud deck. Fades follow world position, height and scene
// depth, so nothing travels with the camera or switches on at a range.
uniform sampler2D field : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform vec2 span;      // camera heights where the climb starts and peaks
uniform vec2 slab;      // deck base and top
uniform float shell;    // 0 at the base, 1 at the top of the deck
uniform float coverage;
uniform float seed;
uniform float opacity;
const vec3 SUN = vec3(-.475,.4,-.784);
varying vec3 world_pos;

void vertex(){
	world_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

float cloud(vec2 xz){
	vec2 p=xz/4800.+seed;
	float body=texture(field,p).r;
	float group=texture(field,p*.31+vec2(.43,.17)).r;
	return body+.55*(group-.5);
}

// Same dawn gradient as sky_orbit.gdshader, so distant cloud melts into it.
vec3 sky_colour(vec3 d,float ascent){
	vec3 sun=normalize(vec3(-.46,.19,-.87));
	float glare=max(0.,dot(d,sun));
	vec3 air=mix(vec3(1.3,.54,.29),vec3(.048,.21,.58),smoothstep(-.055,.29,d.y));
	air+=vec3(1.,.51,.22)*pow(glare,13.)*1.3;
	float high=smoothstep(.1,.96,d.y);
	return mix(air,vec3(.008,.046,.20),smoothstep(.08,.76,ascent)*(.65+.35*high));
}

void fragment(){
	vec3 cam=CAMERA_POSITION_WORLD;
	vec3 ray=world_pos-cam;
	float dist=length(ray);
	vec3 d=ray/dist;
	// Fades that need no texture come first, so clear pixels cost nothing more.
	// A shell level with the camera would show as a hard line, so it yields to its neighbours.
	float alpha=opacity*smoothstep(1.,9.,abs(world_pos.y-cam.y));
	// Seen nearly edge-on from afar the shells part into bands, so they fade there too.
	alpha*=mix(1.,smoothstep(.015,.075,abs(d.y)),smoothstep(300.,900.,dist));
	// The deck thins out far from the launch site and once the car is well above it.
	float reach=length(world_pos.xz-MODEL_MATRIX[3].xz);
	alpha*=1.-smoothstep(5200.,8800.,reach);
	alpha*=1.-smoothstep(200.,560.,cam.y-slab.y);
	// The far plane would cut the deck off along a straight line: fade out before it.
	vec4 edge=INV_PROJECTION_MATRIX*vec4(0.,0.,0.,1.);
	float reach_z=-edge.z/edge.w;
	alpha*=1.-smoothstep(reach_z*.5,reach_z*.97,-VERTEX.z);
	if(alpha<.004) discard;
	// Cumulus: the base is widest and flat, the tops round off.
	float threshold=.74-.42*coverage+.16*shell*shell;
	float body=cloud(world_pos.xz);
	vec2 q=world_pos.xz/760.+seed*3.;
	float detail=texture(field,q).r-.5;
	float dens=body+detail*.2*(1.-smoothstep(.06,.3,body-threshold));
	float mass=smoothstep(threshold,threshold+.15,dens);
	alpha*=mass;
	// Low cloud banks up inland; the launch site itself stands in the clear.
	alpha*=smoothstep(-1350.,-2050.,world_pos.z+500.*(body-.5));
	// Soft contact with the road and rings instead of a cut line.
	float z=textureLod(depth,SCREEN_UV,0.).r;
	vec4 scene=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,z,1.);
	alpha*=smoothstep(0.,22.,-scene.z/scene.w+VERTEX.z);
	// Clear sky between clouds skips the lighting taps.
	if(alpha<.004) discard;
	// Density falling towards the sun marks a sunlit flank.
	float toward=cloud(world_pos.xz+normalize(SUN.xz)*160.);
	float lit=clamp(.36+4.*(body-toward)+.55*shell,0.,1.);
	float under=smoothstep(-20.,30.,world_pos.y-cam.y);
	// From below, thick cores go dark and thin margins glow with sunlight.
	float core=smoothstep(.05,.32,dens-threshold);
	lit=mix(lit,.12+.6*(1.-core)+.25*lit,under*(1.-.6*shell));
	vec3 shade=mix(vec3(.34,.4,.58),vec3(.6,.58,.72),shell);
	vec3 col=mix(shade,vec3(1.85,1.36,1.02),lit);
	float thin=1.-mass;
	col+=vec3(.5,.3,.16)*thin*lit;
	col+=vec3(1.3,.72,.4)*pow(max(0.,dot(d,normalize(vec3(-.46,.19,-.87)))),5.)*thin*1.4;
	float ascent=smoothstep(span.x,span.y,cam.y);
	// Long sight lines turn the cloud into the sky colour behind it.
	col=mix(col,sky_colour(d,ascent),(1.-exp(-dist/3400.))*.95);
	ALBEDO=col;
	ALPHA=alpha;
}
