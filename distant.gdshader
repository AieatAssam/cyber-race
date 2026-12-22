shader_type spatial;
varying vec3 grid;
varying vec3 wp;
#include "res://coverage.gdshaderinc"
void vertex(){
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 vec3 n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
 grid=vec3(dot(wp.xz,normalize(vec2(n.z,-n.x)+.0001))*(.235+.125*INSTANCE_CUSTOM.w+.096*INSTANCE_CUSTOM.z),wp.y/(3.5+INSTANCE_CUSTOM.z),INSTANCE_CUSTOM.z);
}
float hash(vec2 p){
 vec3 q=fract(p.xyx*.1031);
 q+=dot(q,q.yzx+33.33);
 return fract((q.x+q.y)*q.z);
}
#include "res://lod.gdshaderinc"
void fragment(){
 if(lod_hidden(FRAGCOORD.xy,CAMERA_POSITION_WORLD))discard;
 vec2 id=floor(grid.xy);
 vec2 uv=fract(grid.xy);
 float suite=hash(floor(id/vec2(5.,1.))+grid.z*61.);
 // Tenants light a run of windows; each window then differs in brightness.
 float bright=hash(id*1.7+grid.z*9.);
 float light=edge_aa(.57,suite)*edge_aa(.17,hash(id+grid.z))*(.3+1.25*bright*bright);
 float shade=smoothstep(.12,.25,uv.y)*(1.-smoothstep(.78,.93,uv.y));
 float pane=mix(shade*band(-grid.x,.915),.49,smoothstep(260.,810.,distance(CAMERA_POSITION_WORLD,wp)));
 float sky_lobby=band(grid.y*.083,.14)*step(.35,hash(vec2(floor(grid.y*.083),grid.z*13.)));
 float rib=band(grid.x*.20,.055)*smoothstep(650.,140.,distance(CAMERA_POSITION_WORLD,wp));
 float holo_band=band(grid.y*.05+TIME*.08*sign(grid.z-.5),.09)*step(.74,hash(vec2(floor(grid.y*.05),grid.z*29.)));
 // Opaque spandrel and column between the panes, in one of four claddings per tower.
 float tone=fract(grid.z*7.3);
 float solid=1.-smoothstep(.12,.25,uv.y)*band(-grid.x,.915)*(1.-smoothstep(.78,.93,uv.y));
 solid=mix(solid,.42,smoothstep(.15,.6,length(fwidth(grid.xy))));
 vec3 skin=mix(mix(vec3(.10,.075,.055),vec3(.07,.088,.12),step(.28,tone)),mix(vec3(.22,.23,.25),vec3(.30,.27,.24),step(.80,tone)),step(.55,tone));
 ALBEDO=mix(vec3(.021,.044,.072),skin*(.8+.3*hash(id.yy)),solid);
 METALLIC=.61-.35*solid;
 ROUGHNESS=.22+.35*solid;
 vec3 ray=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL);
 vec3 neon=mix(vec3(.012,.15,.29),vec3(.3,.028,.087),grid.z)*band(atan(ray.x,ray.z)*4.,.16)*band(ray.y*9.,.39);
 float rim=pow(1.-max(dot(NORMAL,VIEW),0.),3.);
 vec3 lamp=mix(vec3(.48,.261,.12),vec3(.096,.23,.38),smoothstep(.72,.92,suite));
 vec3 cyber_accent=mix(vec3(.06,.68,.95),vec3(.92,.22,.48),step(.5,grid.z));
 vec3 facade_glow=mix(light*lamp*pane*1.25,vec3(.055,.046,.041),smoothstep(.15,.63,length(fwidth(grid.xy))));
 facade_glow+=cyber_accent*(sky_lobby*.28+rib*.20+holo_band*.32);
 EMISSION=facade_glow*(1.-rim*.48)+mix(neon,mix(vec3(.39,.17,.16),vec3(.043,.103,.22),smoothstep(.08,.52,ray.y)),smoothstep(.01,.32,ray.y))*(.47+rim);
}
