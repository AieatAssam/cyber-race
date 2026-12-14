shader_type spatial;
varying vec3 p;
void vertex(){
 p=VERTEX;
 float crown=clamp(VERTEX.y*.21,0.,1.);
 VERTEX+=NORMAL*(sin(dot(p,vec3(16.2,11.1,2.6)))*.13*crown);
}
void fragment(){
 float cluster=.5+.5*sin(dot(p,vec3(7.2,11.7,8.))+1.8*sin(p.x*14.+p.z*6.));
 float leaf=.5+.5*cos(dot(p,vec3(40.,21.,31.))+cluster*9.);
 leaf=mix(leaf,.5,smoothstep(.01,.085,length(fwidth(p))));
 cluster=mix(cluster,.5,smoothstep(.035,.27,length(fwidth(p))));
 float light=clamp(.52+.4*dot(NORMAL,mat3(VIEW_MATRIX)*vec3(.3,.8,.35))+.3*cluster,0.,1.);
 ALBEDO=mix(vec3(.007,.037,.029),vec3(.14,.36,.093),light*light)*(.6+.4*leaf);
 ROUGHNESS=.78;
 EMISSION=ALBEDO*vec3(.48,.57,.72);
}
