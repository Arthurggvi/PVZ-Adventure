shader_type canvas_item;
render_mode unshaded;
uniform sampler2D platform_tex:filter_linear,repeat_disable;
uniform sampler2D disk_tex:filter_linear,repeat_disable;
uniform vec2 board_x=vec2(1.,0.);
uniform vec2 board_y=vec2(0.,1.);
uniform vec2 board_origin=vec2(0.);
uniform float clock=0.;
varying vec2 world;
varying vec4 tint;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;tint=COLOR;}
float hash2(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise2(vec2 p){
 vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(hash2(i),hash2(i+vec2(1.,0.)),f.x),mix(hash2(i+vec2(0.,1.)),hash2(i+vec2(1.,1.)),f.x),f.y);
}
void fragment(){
 float depth=floor(UV.x*.5)/16.;
 float kind=floor(UV.y*.5);
 vec2 p=vec2(mod(UV.x,2.),mod(UV.y,2.))*2.-1.;
 vec2 board=(board_origin+world.x*board_x+world.y*board_y);
 vec2 uv=board/vec2(1536.,768.);
 float inside=float(all(greaterThanEqual(uv,vec2(0.)))&&all(lessThanEqual(uv,vec2(1.))));
 vec2 ray=(uv-vec2(.58,.43))*vec2(960.,480.);
 float impact=39./sqrt(1.-2./39.)*length(ray)/length(vec2(637.5,length(ray)));
 float horizon=smoothstep(5.23,5.35,impact);
 float bridge=texture(platform_tex,clamp(uv,0.,1.)).a;
 float disk=texture(disk_tex,clamp(uv,0.,1.)).a;
 float behind=smoothstep(.18,.84,depth),deep=smoothstep(.8,2.,depth);
 float mask=mix(1.,inside*horizon*(1.-bridge)*(1.-disk*.55*deep),behind);
 float shape=0.;vec3 rgb=tint.rgb;
 if(kind<.5){
  // Soft, ragged soot filaments, not sprite discs or a ring shockwave.
  float n=noise2(p*3.5+board*.021+vec2(clock*.9,-clock*.65));
  float detail=noise2(p*8.5+board*.044-vec2(clock*1.3,clock*.7));
  float d=dot(p,p*vec2(.82,1.24));
  shape=(1.-smoothstep(.13,1.08,d+(n-.5)*.62))*smoothstep(.13,.68,n*.64+detail*.36);
  float hot=smoothstep(.39,.78,n)*pow(max(0.,1.-abs(p.y)),2.)*(1.-smoothstep(.18,.95,abs(p.x)));
  rgb=mix(rgb,vec3(.57,.31,.65),hot*.37);
 }else if(kind<1.5){
  float d=abs(p.y)*.92+abs(p.x)*.36;
  shape=1.-smoothstep(.42,1.,d);
  rgb=mix(rgb,vec3(.98,.63,.40),smoothstep(.55,.95,1.-abs(p.y))*.23);
 }else{
  float filament=(1.-smoothstep(.05,.88,abs(p.y)))*(1.-smoothstep(.0,1.,abs(p.x)));
  shape=pow(filament,1.35);rgb=mix(rgb,vec3(1.,.76,.63),.4);
 }
 COLOR=vec4(rgb,tint.a*shape*mask);
}

