shader_type spatial;
render_mode blend_add,unshaded,depth_draw_never,shadows_disabled,cull_back;
// Caustics added over the cars and the road as a material overlay (ocean only): the same
// baked flipbook frame and drift as the seabed Decal, world-locked, on up-facing surfaces.
uniform sampler2D tex:source_color,repeat_enable,filter_linear_mipmap;
uniform float strength=0.;
uniform float tile=96.;
uniform vec2 off=vec2(0.);
// Cars: the pattern rides with the car (camera-locked bodies would smear a world-locked
// pattern under temporal AA at 150 m/s), still animated by the flipbook.
uniform float ride=0.;
// Car root position, the same for every part of one car, so the pattern runs across the
// part seams unbroken (NODE_POSITION_WORLD differs per part).
instance uniform vec3 root=vec3(0.);
uniform vec3 tint:source_color=vec3(.7,1.,.95);
void fragment(){
 vec3 w=(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz;
 vec3 n=(INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz;
 vec2 at=w.xz-root.xz*ride;
 vec3 c=texture(tex,(at-off*(1.-ride))/tile).rgb;
 ALBEDO=pow(c,vec3(2.2))*2.2*tint*strength*smoothstep(-.1,.7,n.y);
 ALBEDO=clamp(ALBEDO,vec3(0.),vec3(6.));
}
