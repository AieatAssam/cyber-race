shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled,fog_disabled;
// One shell of burning stars. Each is a camera-facing ribbon laid along the path it has just flown.
// NORMAL is its direction, UV.x -1..1 across, UV.y 0 tail .. 1 star, UV2 two random numbers.
instance uniform vec4 tint:source_color=vec4(1.);
instance uniform float age=0.; // 0 burst .. 1 gone
instance uniform float reach=26.;
varying vec2 rnd;
varying float thin;
varying float born;
varying float across;
vec3 at(vec3 dir,float t){
 // Drag stops the star early, then it only sinks. A quarter of them make a slower inner heart.
 float throw=reach*(rnd.x<.24?.46+.3*rnd.x:.93+.09*rnd.x);
 return dir*throw*(1.-exp(-4.6*t))-vec3(0.,reach*.50*t*t,0.);
}
void vertex(){
 rnd=UV2;
 float willow=step(27.,reach);
 float trail=mix(.10+.08*rnd.y,.34+.16*rnd.y,willow)*smoothstep(0.,.22,age);
 float t=max(0.,age-trail*(1.-UV.y));
 vec3 p=(MODELVIEW_MATRIX*vec4(at(NORMAL,t),1.)).xyz;
 vec3 along=mat3(MODELVIEW_MATRIX)*(at(NORMAL,t+.01)-at(NORMAL,max(0.,t-.01)));
 vec3 side=normalize(cross(along,p)+vec3(1e-5));
 float pixel=-p.z*2./(VIEWPORT_SIZE.y*abs(PROJECTION_MATRIX[1][1]));
 float want=.05+.07*UV.y;
 float w=max(want,pixel*1.1);
 thin=want/w;
 born=smoothstep(.0,.16,t);
 // A shell only tens of pixels wide keeps fewer stars, or their minimum width fills it in.
 if(fract(rnd.x*7.3+rnd.y)>clamp(reach/pixel/110.,.3,1.)) w=0.;
 across=UV.x;
 POSITION=PROJECTION_MATRIX*vec4(p+side*UV.x*w,1.);
}
void fragment(){
 float life=1.-smoothstep(.50+.30*rnd.x,.70+.30*rnd.x,age);
 float gutter=mix(1.,.25+.75*step(.5,fract(rnd.y*37.+age*(17.+rnd.x*21.))),smoothstep(.5,.75,age));
 vec3 hue=rnd.x<.24?mix(tint.gbr,vec3(1.,.8,.5),.45):tint.rgb;
 vec3 ember=mix(hue,vec3(1.,.36,.09),.35+.4*smoothstep(.3,.9,age));
 float star=smoothstep(.86,1.,UV.y);
 float tail=pow(UV.y,2.6)*born;
 vec3 c=ember*tail*1.9+mix(hue,vec3(1.),.45)*star*(6.+6.*(1.-smoothstep(.0,.14,age)));
 ALBEDO=c*life*gutter*mix(.15,1.,thin)*(1.-across*across);
}
