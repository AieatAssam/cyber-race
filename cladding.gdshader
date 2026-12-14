shader_type spatial;
uniform vec4 metal_color:source_color;
uniform bool concrete;
uniform bool carbon;
varying vec3 surface;
varying vec3 axis;
#include "res://coverage.gdshaderinc"
void vertex(){
 surface=VERTEX*vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
 axis=abs(NORMAL);
}
uniform sampler2D micro:repeat_enable,filter_linear_mipmap_anisotropic;
uniform float relief=1.;
void fragment(){
 vec2 p=axis.x>.5 ? surface.zy : (axis.y>.5 ? surface.xz : surface.xy);
 vec4 surface_map=vec4(.5,.5,.5,1.);
 if(relief>.5 && length(VERTEX)<75.)surface_map=texture(micro,p*.62);
 float height=surface_map.b;
 p+=VIEW.xy*(height-.5)*.004;
 vec2 tile=vec2(2.75,1.36);
 vec2 q=abs(mod(p+tile*.5,tile)-tile*.5);
 vec2 fw=max(fwidth(p),vec2(.0001));
 float seam=max(1.-smoothstep(.004,.013+fw.x,q.x),1.-smoothstep(.004,.013+fw.y,q.y));
 float rivet=1.-smoothstep(.018,.028+fw.x,length(q-vec2(.075)));
 float louvre=edge_aa(q.y,.19)*edge_aa(.22,q.x)*band(-p.y*19.,.44);
 float detail=1.-smoothstep(.018,.17,max(fw.x,fw.y));
 float hash=fract(sin(dot(floor(p/tile),vec2(41.3,17.7)))*573.4);
 hash=mix(hash,.5,smoothstep(.15,.9,length(fw)));
 float wear=detail*(rivet*.52+seam*.7+louvre*.5);
 ALBEDO=metal_color.rgb*(.72+hash*.34)*(1.-wear);
 ROUGHNESS=.26+.085*hash+.36*wear;
 METALLIC=.66;
 if(concrete){float stain=.5+.5*sin(p.x*15.+sin(p.x*26.)); ALBEDO*=.85-.27*stain*exp(-q.y*3.); METALLIC=.04; ROUGHNESS=.84;}
 if(carbon){EMISSION=vec3(.009,.014,.023); float weave=sin(p.x*1600.)*sin(p.y*1600.)*(1.-smoothstep(.0006,.003,length(fw))); ALBEDO*=.8+.2*weave; ROUGHNESS=.36+.09*weave;}
 AO=surface_map.a*(1.-wear*.53);
 ROUGHNESS=slope_roughness(surface_map.rg*.39,ROUGHNESS+detail*.07*(height-.5));
 NORMAL=normalize(NORMAL+vec3(surface_map.rg-.5,0.)*.39+vec3(.11,-.19,0.)*(wear+detail*.16*(height-.5)));
}
