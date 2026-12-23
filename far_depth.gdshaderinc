// For what stands beyond the view range (preserve.gd). It is drawn at its true size and place; only the
// depth is squeezed into the last 2% before the far plane, keeping its order, so it is never clipped
// and everything really nearer covers it.
uniform float far_plane=950.;
vec4 far_clip(mat4 projection,vec3 view,float behind){
 vec4 p=projection*vec4(view,1.);
 float edge=far_plane*.98;
 float d=p.w+behind;
 if(d>edge) d=far_plane*(.98+.0185*(1.-exp((edge-d)/3000.)));
 if(d!=p.w && p.w>1.) p.z=(projection[3][2]-projection[2][2]*d)/d*p.w;
 return p;
}
// Haze stays continuous, but builds at a quarter of the rate past `start`, so far landmarks stay legible.
vec3 far_haze(vec3 view,float start){
 float d=length(view);
 return d>start?view*((start+(d-start)*.25)/d):view;
}
