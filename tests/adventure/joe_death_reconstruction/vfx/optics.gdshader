// V7唯一读屏：临界空间折射、单次过曝、定向撕裂与曝光恢复。HUD在其上方。
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_tex:hint_screen_texture,filter_linear,repeat_disable;
uniform vec2 subject=vec2(.5);
uniform vec2 direction=vec2(-1.,-.16);
uniform float burst_age=-7.;
uniform float charge=0.;
uniform float amount=1.;
uniform float local_only=1.;
uniform float clock=0.;
vec2 safe(vec2 p){return clamp(p,vec2(.001),vec2(.999));}
float rnd(float x){return fract(sin(x*127.1)*43758.5453);}
void fragment(){
 vec2 uv=SCREEN_UV;
 vec2 dir=normalize(direction+vec2(.00001));
 vec2 n=vec2(-dir.y,dir.x);
 vec2 d=uv-subject;
 float x=dot(d,dir),y=dot(d,n);
 float a=max(burst_age,0.);
 float pre=1.-step(0.,burst_age);
 float field=smoothstep(3.08,6.35,clock)*pre*(1.-smoothstep(6.44,6.60,clock));
 float hush=smoothstep(6.39,6.57,clock)*pre;
 float local=exp(-pow(x/.42,2.)-pow(y/.31,2.));
 float mask=mix(.78+.22*local,local,local_only);
 float active=step(0.,burst_age);
 float peak=exp(-a*16.)*active;
 float tear=exp(-pow((a-.045)/.20,2.))*active;
 float wave_r=.025+a*1.48;
 float metric=length(vec2(x,y*1.32));
 float front=exp(-pow((metric-wave_r)/(.042+a*.035),2.))*active*exp(-a*2.4);
 float bands=floor(y*87.+clock*19.);
 float shear=(rnd(bands+floor(clock*29.)*17.)-.5)*step(.34,rnd(bands*7.1));
 // 先扰动再撕开；主峰不能被微弱局部折射取代。
 vec2 warp=uv+dir*(shear*tear*.20+x*tear*.24)*mask;
 warp+=dir*(sin(y*102.+clock*10.)*.009*field+x*.048*field)*local;
 warp+=n*y*.045*field*local;
 warp-=normalize(d+vec2(.00001))*front*.038*mask;
 vec2 split=dir*(tear*.019+front*.009+field*.0035)*mask;
 vec3 c=texture(scene_tex,safe(warp)).rgb;
 c.r=texture(scene_tex,safe(warp+split)).r;
 c.b=texture(scene_tex,safe(warp-split)).b;
 vec3 smear=vec3(0.);
 for(int i=1;i<=5;i++){
  float u=float(i);
  vec2 p=warp-dir*u*(tear*.016+front*.008+field*.0025);
  smear+=max(texture(scene_tex,safe(p)).rgb-.54,0.)*(1.-u*.11);
 }
 c+=smear*(tear*.25+front*.14+field*.11)*mask;
 float eye=exp(-pow(x/.26,2.)-pow(y/.17,2.));
 c*=1.-hush*.70*mask;
 c*=1.-field*.27*mask*(1.-eye*.75);
 // 一次爆光，低持续时间；不进行重复全屏闪烁。
 c=mix(c,vec3(.94,.985,1.),clamp(peak*mask*(.72+.28*eye),0.,1.));
 c+=vec3(.12,.35,.74)*(front*.26+tear*.22)*mask;
 float slit=exp(-pow(y/(.006+tear*.017),2.))*exp(-abs(x)*5.);
 c+=vec3(.50,.80,1.)*slit*(field*.22+peak*.95)*mask;
 float vignette=smoothstep(.24,.83,length((uv-.5)*vec2(1.28,1.)));
 c*=1.-vignette*(.19*field+.14*hush)*(1.-local_only);
 float cine=smoothstep(0.,.52,clock)*(1.-smoothstep(10.4,11.55,clock))*(1.-local_only);
 float bar=.052*cine;
 if(uv.y<bar||uv.y>1.-bar)c=vec3(.006,.008,.012);
 COLOR=vec4(clamp(c,0.,1.),1.);
}
