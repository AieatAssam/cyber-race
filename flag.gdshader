shader_type spatial;
render_mode cull_disabled;
// Feather-flag cloth: UV.x runs from the mast sleeve to the free edge, UV.y up.
uniform sampler2D tex:source_color,filter_linear_mipmap_anisotropic;
varying float hue;
varying float fold;
void vertex(){
 vec3 root=MODEL_MATRIX[3].xyz;
 hue=fract(root.x*.013+root.z*.0071);
 float u=UV.x,t=TIME*4.6+root.x*.21+root.z*.17;
 float gust=.75+.25*sin(TIME*.9+root.z*.03);
 // Ripples run from the mast to the free edge and grow on the way.
 float a=gust*u*(.3+.7*u),da=gust*(.3+1.4*u);
 float p=8.*u-t+UV.y*2.6,q=17.*u-1.8*t-UV.y*5.;
 float d=.15*sin(p)+.045*sin(q);
 float slope=(da*d+a*(1.2*cos(p)+.77*cos(q)))/2.1;
 VERTEX.x+=a*d;
 VERTEX.y-=.06*a*a;
 NORMAL=normalize(NORMAL+vec3(0.,0.,slope)*sign(NORMAL.x));
 fold=slope;
}
void fragment(){
 vec3 c=texture(tex,UV).rgb;
 // Three dye lots; the sun and the pale bands keep their colour.
 vec3 lot=hue<.34?c:(hue<.67?vec3(c.b*.95,c.g*.3,c.r*.6):mix(c,c.grb,.55));
 c=mix(lot,c,smoothstep(-.05,.02,c.r-c.b));
 ALBEDO=c*(1.-.18*clamp(abs(fold),0.,1.));
 ROUGHNESS=.78;
 SPECULAR=.25;
 BACKLIGHT=c*.55; // thin polyester lets the sun through
}
