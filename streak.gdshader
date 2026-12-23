shader_type spatial;
render_mode skip_vertex_transform,unshaded,blend_premul_alpha,depth_draw_never,cull_disabled,shadows_disabled;
// Sparks and vapour thrown off a car at 150 m/s, as a camera's open shutter records them:
// each particle is drawn along the path it moves past the lens in one exposure.
uniform vec3 car=vec3(0.);       // the car's velocity, m/s
uniform float shutter=.012;      // seconds
uniform float width=.03;         // metres
uniform float glow=1.;           // 1 adds light (sparks), 0 covers (smoke)
uniform float soft=0.;           // 0 hot core, 1 vapour
varying float fade;
void vertex(){
 vec3 at=MODEL_MATRIX[3].xyz;
 vec3 run=(normalize(MODEL_MATRIX[1].xyz+vec3(0.,1e-5,0.))*9.-car)*shutter;
 float len=max(length(run),width);
 vec3 dir=normalize(run+vec3(0.,1e-5,0.));
 vec3 eye=CAMERA_POSITION_WORLD-at;
 vec3 side=cross(dir,eye);
 side=length(side)>1e-4?normalize(side):vec3(1.,0.,0.);
 // Thin sparks never fall under a pixel or so: they would crawl.
 float w=max(width,length(eye)*.0012);
 float puff=fract(sin(float(INSTANCE_ID)*12.9898)*43758.5453);
 w*=1.+soft*(2.+5.*puff)*INSTANCE_CUSTOM.y;
 // Vapour trails back from where it leaves the car, never forward through the bodywork.
 vec3 p=at+dir*len*(VERTEX.y+.5*soft)+side*w*VERTEX.x;
 // An idle emitter keeps its particles at zero size: leave them there, or each draws a full bar over the car.
 if(dot(MODEL_MATRIX[1].xyz,MODEL_MATRIX[1].xyz)<1e-6) p=at;
 VERTEX=(VIEW_MATRIX*vec4(p,1.)).xyz;
 NORMAL=vec3(0.,0.,1.);
 // Streaked puffs overlap many deep: each is thin and uneven, so the trail stays a haze.
 fade=(1.-INSTANCE_CUSTOM.y)*mix(width/w,puff*puff*mix(.5,.12,glow),soft);
 // A puff about to pass the lens would show as a hard bar.
 fade*=smoothstep(mix(.3,1.5,soft),mix(1.6,5.5,soft),length(eye));
}
void fragment(){
 float x=UV.x*2.-1.;
 float y=UV.y*2.-1.;
 float a=mix(exp(-x*x*7.),pow(max(1.-x*x,0.),2.),soft)*(1.-smoothstep(mix(.55,.1,soft),1.,abs(y)))*fade*COLOR.a;
 ALBEDO=COLOR.rgb*a;
 ALPHA=clamp(a,0.,1.)*(1.-glow);
}
