shader_type spatial;
render_mode cull_disabled;
// Birds and rays: vertex colour, plus a wing beat that starts at the shoulder and reaches the
// tip late. `flap` is beats in radians a second; birds beat in bursts and glide between them.
instance uniform float phase=0.;
instance uniform float drift=0.;
instance uniform float flap=0.;
uniform float motion=1.;
uniform float wet=0.;
void vertex(){
 float t=TIME*motion+phase;
 float out_=UV2.x;
 float burst=mix(smoothstep(-.5,.3,sin(t*.55)),1.,wet);
 float a=out_*(mix(.16,.05,wet)+burst*(mix(.42,.34,wet)*sin(t*flap)+mix(.3,.5,wet)*out_*sin(t*flap-1.1)));
 float s=sign(VERTEX.x);
 float r=abs(VERTEX.x);
 VERTEX.x=s*r*cos(a);
 VERTEX.y+=r*sin(a);
 NORMAL.xy=mat2(vec2(cos(a),s*sin(a)),vec2(-s*sin(a),cos(a)))*NORMAL.xy;
 VERTEX.y+=drift*sin(t*.64);
}
void fragment(){
 NORMAL=FRONT_FACING?NORMAL:-NORMAL;
 ALBEDO=COLOR.rgb;
 ROUGHNESS=mix(.85,.38,wet);
 SPECULAR=mix(.2,.5,wet);
 // Sun through the feathers.
 BACKLIGHT=COLOR.rgb*.35*(1.-wet);
}
