uniform vec4 metal_color:source_color;
uniform bool concrete;
uniform bool carbon;
uniform sampler2D micro:repeat_enable,filter_linear_mipmap_anisotropic;
uniform float relief=1.;
varying vec3 surface;
varying vec3 axis;
varying vec2 place;
varying float trim; // cockpit parts: 1 hard trim, 2 suede
#include "res://coverage.gdshaderinc"
void vertex(){
 vec3 size=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
 // city.gd's unit box: open its zero-width edge faces into a bevel of the same width on every side.
 float cut=0.;
 if(UV2.y==7.){
  float thin=min(size.x,min(size.y,size.z));
  // Narrower than a pixel far off: close it again, and the collapsed faces cost nothing.
  float away=distance((MODEL_MATRIX*vec4(VERTEX,1.)).xyz,CAMERA_POSITION_WORLD);
  cut=min(thin*.22,.035+.018*thin)*(1.-smoothstep(38.+30.*thin,55.+45.*thin,away));
  VERTEX-=sign(VERTEX)*(1.-abs(NORMAL))*cut/size;
 }
 surface=VERTEX*size;
 axis=abs(NORMAL);
 trim=max(UV2.y-7.,0.);
 place=vec2(INSTANCE_CUSTOM.a,cut);
}
void fragment(){
#ifdef DITHERED
 if(lod_hidden(FRAGCOORD.xy,CAMERA_POSITION_WORLD))discard;
#endif
 vec2 p=axis.x>.5 ? surface.zy : (axis.y>.5 ? surface.xz : surface.xy);
 vec4 surface_map=vec4(.5,.5,.5,1.);
 vec2 footprint=fwidth(p);
 float resolved=(1.-smoothstep(.016,.094,length(footprint)))*(1.-smoothstep(17.,49.,length(VERTEX)));
 if(relief>.5 && resolved>0.)surface_map=mix(surface_map,texture(micro,p*(trim>.5?5.:.62),1.2),resolved);
 float height=surface_map.b;
 p+=VIEW.xy*(height-.5)*.004;
 vec2 tile=vec2(2.75,1.36);
 vec2 q=abs(mod(p+tile*.5,tile)-tile*.5);
 vec2 fw=max(fwidth(p),vec2(.0001));
 float seam=max(1.-smoothstep(.004,.013+fw.x,q.x),1.-smoothstep(.004,.013+fw.y,q.y));
 float rivet=1.-smoothstep(.018,.028+fw.x,length(q-vec2(.075)));
 float louvre=edge_aa(q.y,.19)*edge_aa(.22,q.x)*band(-p.y*19.,.44);
 float detail=trim>.5?0.:1.-smoothstep(.012,.105,max(fw.x,fw.y)); // no building seams indoors
 float hash=fract(sin(dot(floor(p/tile),vec2(41.3,17.7)))*573.4);
 hash=mix(hash,.5,smoothstep(.15,.9,length(fw)));
 float wear=detail*(rivet*.52+seam*.7+louvre*.5);
 // Weather, on city.gd's batched scenery only: every part is soiled to its own degree.
 float grime=.6*max(place.x,0.);
 ALBEDO=metal_color.rgb*((place.x>.001?.8:.72)+hash*.34)*(1.-wear)*mix(vec3(1.),vec3(.52,.47,.43),grime);
 ROUGHNESS=.26+.085*hash+.36*wear+.24*grime;
 METALLIC=.66-.34*grime;
 if(concrete){float stain=.5+.5*sin(p.x*15.+sin(p.x*26.))*resolved; ALBEDO*=.85-.27*stain*exp(-q.y*3.); METALLIC=.04; ROUGHNESS=.84;}
 if(carbon){EMISSION=vec3(.009,.014,.023); float weave=sin(p.x*1600.)*sin(p.y*1600.)*(1.-smoothstep(.00035,.0017,length(fw))); ALBEDO*=.8+.2*weave; ROUGHNESS=.36+.09*weave;}
 // Paint rubs off along the bevel.
 if(place.y>0. && fw.x<2.*place.y){
  float corner=smoothstep(.0,.25,1.-max(axis.x,max(axis.y,axis.z)))*(1.-smoothstep(.5,2.,fw.x/place.y));
  ALBEDO=mix(ALBEDO,metal_color.rgb*1.5+.05,corner*(.35+.5*height));
 }
 if(trim>1.5){
  // Brushed nap: matt, with a pale rim where the fibres catch the light.
  float nap=texture(micro,p*17.).b;
  ALBEDO=vec3(.022,.023,.027)*(.75+.5*nap)+.05*pow(1.-abs(dot(NORMAL,VIEW)),3.);
  ROUGHNESS=.94;
  METALLIC=0.;
 }
 AO=surface_map.a*(1.-wear*.53);
 vec2 normal_slope=surface_map.rg*.39+vec2(.11,-.19)*(wear+detail*.16*(height-.5));
 NORMAL=normalize(NORMAL+vec3(surface_map.rg-.5,0.)*.19+vec3(.11,-.19,0.)*(wear+detail*.16*(height-.5)));
 ROUGHNESS=slope_roughness(normal_slope,ROUGHNESS+detail*.07*(height-.5));
 ROUGHNESS=max(ROUGHNESS,clamp(length(fwidth(NORMAL))*.65,0.,.55));
}
