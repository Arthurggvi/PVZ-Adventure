shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec2 rect_origin;
uniform vec2 rect_size;
uniform vec2 center;
uniform vec2 palms;
uniform float radius = 2.;
uniform float clock = 0.;
uniform float motion_clock = 0.; // 真实秒数驱动球体对流与尾流。
uniform float power = 0.;
uniform float age = -1.;
uniform float trail_length = 0.;
float sat(float x){return clamp(x,0.,1.);}
float n(int k,vec2 p){vec4 a=texture(noise_tex,(p+.5)/512.);return k==0?a.r:k==1?a.g:k==2?a.b:a.a;}
float gauss(float x){return exp(-x*x);}
// 尾流噪声源并非周期纹理；镜像坐标和半像素内缩消除首尾跳变，保留球面原采样。
float wake_noise(int k,vec2 p){
 vec2 mirrored=clamp(vec2(512.)-abs(mod(p+.5,1024.)-512.),vec2(.5),vec2(511.5))/512.;
 vec4 a=texture(noise_tex,mirrored);return k==0?a.r:k==1?a.g:k==2?a.b:a.a;
}
void fragment(){
 // All optical geometry remains world-space, normalized to the approved 218px reference body.
 vec2 world=rect_origin+UV*rect_size; vec2 d=(world-center)*218./550.; float r=max(radius*218./550.,2.);
 vec2 p=d/r; float rr=length(p); float a=atan(p.y,p.x); float t=motion_clock; float q=power;
 float edge=1.+.026*sin(a*7.+t*3.1)+.019*sin(a*13.-t*4.4)+.025*sin(a*3.-t*2.);
 vec2 uv=p/edge; float z=sqrt(max(0.,1.-dot(uv,uv)));
 float lng=atan(uv.x,z+.0001)*81.5+t*26.; float lat=asin(clamp(uv.y,-1.,1.))*163.;
 float w=n(1,vec2(lng+35.*sin(lat*.018+t),lat-t*9.));float w2=n(2,vec2(lng-t*17.,lat+t*14.));
 vec2 s=vec2(lng+61.*(w-.5)+15.*sin(lat*.04+t*1.9),lat+52.*(w2-.5)+23.*sin(lng*.034-t*1.6));
 float n0=n(0,s),n1=n(1,s*vec2(1.32,1.25)+vec2(t*8.,-t*4.)),n2=n(2,s*vec2(1.7,1.65)+vec2(-t*5.,t*9.)),n3=n(3,s*2.1-vec2(0.,t*19.));
 float cloud=.46*n0+.30*n1+.17*n2+.07*n3;
 float ridge=gauss((n1+.30*n0-.64)/.055),ridge2=gauss((n2+.18*n1-.58)/.035);
 float hot=sat(.16+sat((cloud-.34)*3.1)*.84+ridge*.30+ridge2*.12);
 vec3 rgb=vec3(.20+.90*pow(hot,1.4),.035+1.01*pow(hot,1.9),.47+.79*hot)*(.58+.42*z)*1.38;
 rgb+=gauss((rr-edge)/(.026+.018*q))*vec3(.55,.26,.43);
 float a0=a+.15*sin(rr*5.1+t*2.3)+.07*sin(rr*13.-a*3.+t*3.);float rr0=rr+.14*sin(a*5.+t*2.)+.09*sin(a*11.-t*3.4);
 vec2 f=vec2(cos(a0),sin(a0))*(1.+(rr0-1.)*.48)*200.+vec2(t*31.,-t*17.);
 float v=n(1,f),b=n(2,f*vec2(1.23,1.5)+vec2(-t*25.,t*15.)),c=n(3,f*vec2(2.3,2.)+vec2(t*11.,-t*38.));
 float active=n(0,vec2(cos(a),sin(a))*185.+vec2(t*11.,-t*9.));
 float ext=max(.025,(active-.22)*(.14+.80*q))*(.35+.65*v);
 float env=exp(-max(0.,rr-edge)/(ext+.018)*2.5);
 float flame=sat((.60*v+.28*b+.12*c-.39)*3.4)*env*sat((rr-edge+.05)/.09);
 float fissure=sat((b+.30*v-.78)*3.6)*env*sat((rr-edge+.035)/.07);
 float corona=sat((active-.45)*3.7)*exp(-max(0.,rr-edge)/(.08+.36*q))*sat((rr-edge+.05)/.10)*sat((v+.22*b-.52)*3.5);
 float glow=exp(-max(0.,rr-edge)/(.14+.18*q))*(.36+.64*q);
 vec3 halo=(glow*vec3(.12,.035,.25)+flame*vec3(.95,.39,1.4)*(.55+q*.60)+fissure*vec3(1.26,1.06,1.38)*(.48+q)+corona*vec3(1.09,.49,1.35)*q)*.9;
 float alpha=sat((edge-rr)*r/1.7+.5);
 rgb+=flame*vec3(.35,.20,.35);
 // Wide environmental spill and ground reflection, plus motion-swept turbulent wake.
 float spill=exp(-max(0.,length(d)-r)/(25.+r*.57))*pow(q,.85);
 float ground=gauss((world.y+18.)/(55.+radius*.15))*gauss((world.x-center.x)/(radius*1.28+10.))*q;
 halo+=spill*vec3(.13,.036,.15)+ground*vec3(.20,.06,.27);
 if(age>=0.){
  // 真实历史长度只决定衰减尺度；不同流束的终点错开且连续收尖。
  float dx=d.x-r*.32;float support=max(45.,trail_length+r*.68);
  float u=max(0.,dx)/support;
  float tn=wake_noise(1,vec2(dx*.22+t*48.,d.y*.86-t*25.));float tn2=wake_noise(2,vec2(dx*.11+t*58.,d.y*1.35+t*12.));
  float seed=wake_noise(0,vec2(d.y*.55+t*9.,d.y*.19-t*6.));
  float reach=support*(.78+.38*seed)+r*.18;
  float tail=1.-smoothstep(.26,1.18,max(0.,dx)/reach);
  float taper=tail*tail*(3.-2.*tail);
  float spread=r*max(.14,.76+.18*sin(u*3.8)-.52*smoothstep(.18,1.15,u));
  float yw=d.y+(tn-.5)*r*.48+18.*sin(u*7.+t*2.5);
  float density=smoothstep(.22,.76,tn*.6+tn2*.4);
  float den=gauss(yw/max(12.,spread)/(.45+.55*tn))*smoothstep(-r*.19,35.,dx)*taper*density*smoothstep(0.,.22,age);
  float wh=smoothstep(.22,.88,den)*exp(-max(0.,dx)/(trail_length*.57+120.))*taper;
  vec3 wake=den*vec3(.67,.23,.89)*1.42+wh*vec3(.96,.63,1.08)*1.2;
  // 光学软膝只作用于尾流，不改变已批准的恒星球体材质。
  halo+=wake/(1.+.55*max(0.,max(wake.r,max(wake.g,wake.b))-.72));
  float bow=gauss((rr-(1.10+.15*(tn-.5)))/(.019+.018*tn))*sat(-d.x/(r*.65))*smoothstep(0.,.33,age)*sat((tn-.35)*3.5);
  halo+=bow*vec3(1.43,.68,1.5);
  if(age<.42){vec2 dd=(world-palms)*218./550.;float sn=wake_noise(1,vec2(dd.x*.11+age*160.,dd.y*1.5));float main=exp(-age*7.)*sat((540.+1100.*age-abs(dd.x))/75.)*gauss((dd.y+.12*dd.x+(sn-.5)*38.)/(16.+abs(dd.x)*.15))*sat((sn-.19)*3.);float blow=exp(-age*5.8)*sat(dd.x/35.)*gauss((dd.y-.12*dd.x+(sn-.5)*42.)/(17.+.16*max(dd.x,0.)))*sat((sn-.27)*3.);halo+=main*vec3(2.05,1.25,2.2)+blow*vec3(1.85,.78,2.);}
 }
 float intensity=age<0.?smoothstep(4.8,6.9,clock)*(.60+.40*pow(sin(t*5.1+.65*sin(t*8.)),2.)):exp(-age*.68);
 vec2 p1=vec2(d.x*.12-t*42.,d.y*.70+t*25.);vec2 p2=vec2(d.x*.21+t*62.,d.y*.82-t*17.);
 float pn=age<0.?n(1,p1):wake_noise(1,p1);float pn2=age<0.?n(2,p2):wake_noise(2,p2);
 float swirl=d.y+(pn-.5)*(45.+r*.24)+(d.x>0.?-.32:.16)*d.x;
 float sheet=gauss(swirl/(21.+abs(d.x)*.10))*sat((pn+.31*pn2-.52)*2.6)*sat((abs(d.x)-r*.78)/(r*.8+2.))*intensity;
 if(age>=0.){
  float along=max(0.,d.x-r*.60);
  float width=max(50.,trail_length*.70+r*.67);
  float varied=wake_noise(0,vec2(d.y*.35+t*9.,d.y*.64-t*7.));
  sheet*=exp(-pow(along/(width*(.76+.40*varied)),1.7))*(1.-smoothstep(.55,1.55,along/width));
 }
 halo+=sheet*vec3(.75,.48,.85)*1.25;
 // Tone-map bright plasma without erasing the convective cell structure.
 rgb=clamp(rgb,vec3(0.),vec3(3.));rgb=mix(rgb,.82+.18*(1.-exp(-(rgb-.82)*3.1)),step(vec3(.82),rgb));
 float window=smoothstep(0.,.15,UV.x)*smoothstep(0.,.16,1.-UV.x)*smoothstep(0.,.16,UV.y)*smoothstep(0.,.16,1.-UV.y);
 COLOR=vec4(clamp(rgb*alpha+halo,0.,1.),alpha)*window;
}
