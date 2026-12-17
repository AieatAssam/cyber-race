shader_type sky;
// THE DROWNED COAST sky: storm (heavy scud, a bruised horizon), under (looking up at the
// lit surface from the deep, black below) and sunny (the floating city's clear noon).
uniform float storm=1.;
uniform float under=0.;
uniform float sunny=0.;
float h21(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float vn(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
float fbm(vec2 p){float s=0.,a=.5;for(int i=0;i<5;i++){s+=a*vn(p);p*=2.03;a*=.5;}return s;}
void sky(){
 vec3 d=EYEDIR;
 float t=TIME;
 float h=max(d.y,0.);
 vec2 uv=d.xz/(d.y+.12);
 // Storm: two decks of racing cloud.
 float c1=fbm(uv*1.3+vec2(t*.05,t*.02));
 float c2=fbm(uv*3.1-vec2(t*.09,0.));
 vec3 st=mix(vec3(.13,.15,.17),vec3(.025,.03,.04),smoothstep(.35,.75,c1*.7+c2*.4));
 st+=vec3(.12,.14,.16)*pow(smoothstep(.5,.2,c2),3.)*smoothstep(.0,.3,h);
 st=mix(vec3(.2,.23,.25),st,smoothstep(0.,.22,h));
 st=mix(st,vec3(.04,.05,.06),smoothstep(0.,-.2,d.y));
 // Sunny: deep blue zenith, pale turquoise horizon, puffs of cumulus, the sun.
 vec3 sd=normalize(vec3(.35,.62,-.7));
 vec3 sn=mix(vec3(.5,.8,.95),vec3(.06,.26,.72),pow(h,.5));
 float cu=smoothstep(.55,.8,fbm(uv*.9+vec2(t*.006,0.)))*smoothstep(0.,.18,h);
 sn=mix(sn,vec3(1.,.99,.97),cu*.85);
 float sdot=max(dot(d,sd),0.);
 sn+=vec3(1.,.95,.85)*(pow(sdot,900.)*40.+pow(sdot,12.)*.35);
 sn=mix(sn,vec3(.06,.3,.36),smoothstep(0.,-.15,d.y));
 // Under: a bright rippling ceiling, a cone of light (Snell's window), black depths.
 float rip=fbm(uv*2.+t*.2);
 vec3 un=mix(vec3(.0,.012,.02),vec3(.05,.3,.33)*(.6+rip),smoothstep(-.2,.6,d.y));
 un+=vec3(.6,.9,.85)*pow(max(d.y,0.),6.)*1.5;
 vec3 col=st;
 col=mix(col,sn,sunny);
 col=mix(col,un,under);
 COLOR=col;
}
