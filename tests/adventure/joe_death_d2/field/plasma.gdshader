// One continuous 3D emission and absorption field. Separate the high-temperature
// electron emission from optical depth so the foreground never paints over the hot core.
shader_type canvas_item;
render_mode unshaded,blend_premul_alpha;
uniform vec2 core=vec2(0.);
uniform vec2 origin=vec2(0.);
uniform float clock=0.;
uniform float age=-10.;
uniform float column=0.;
uniform float load_amount=0.;
uniform float residual=0.;
uniform float hush=0.;
uniform float scope=1.;
uniform bool rear=false;
uniform sampler2D platform_tex:filter_linear,repeat_disable;
uniform sampler2D density_atlas:filter_linear,repeat_disable;
varying vec2 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;}
vec2 slice_uv(float z,vec2 xy){
 return (vec2(mod(z,8.),floor(z/8.))*68.+vec2(2.5)+fract(xy)*64.)/544.;
}
vec3 gas(vec3 p){
 float z=fract(p.z)*64.;float k=floor(z);
 return mix(texture(density_atlas,slice_uv(k,p.xy)).rgb,
 texture(density_atlas,slice_uv(mod(k+1.,64.),p.xy)).rgb,fract(z));
}
vec4 over(vec4 a,vec4 b){return vec4(b.rgb+a.rgb*(1.-b.a),b.a+a.a*(1.-b.a));}
vec3 spectrum(float temperature){
 vec3 c=mix(vec3(.17,.018,.58),vec3(.28,.34,1.),smoothstep(.03,.56,temperature));
 return mix(c,vec3(.88,.97,1.),smoothstep(.52,1.03,temperature));
}
vec4 column_sample(vec3 p,float power){
 float y=p.y;
 // Broad axial cores separated by a dense, advected, absorbing sheath.
 // The high aspect ratio of the flow stretches its turbulence vertically.
 vec3 slow=gas(vec3(p.x*.17,y*.055-clock*.15,p.z*.21));
 vec3 fine=gas(vec3(p.x*.75,y*.145-clock*.41,p.z*.71));
 vec3 fast=gas(vec3(p.x*1.04,y*.26-clock*.64,p.z*.93));
 float radial=length(p.xz);
 float density=0.;vec3 emission=vec3(0.);
 for(int j=0;j<3;j++){
  float k=float(j);
  vec2 axis=vec2((k-1.)*.73,.33*sin(k*2.4+y*.29+clock*.61));
  axis.x+=.17*sin(y*.62+k*2.8+clock*.84)+.36*(slow.r-.5);
  axis.y+=.24*(slow.g-.5);
  float dist=length(p.xz-axis);
  float shape=mix(.78,1.28,slow.g);
  float hot_r=(.118+.050*slow.g+.034*fast.r)*(j==1?1.14:.87);
  float hot=exp(-pow(dist/max(.07,hot_r),2.));
  float ion=exp(-pow(dist/(.28+.065*fine.r),2.));
  float skin=1.-smoothstep(.26,.46,dist/shape+(fine.r-.5)*.22);
  float rip=smoothstep(.31,.66,fine.g+.16*sin(y*.95+k*2.3));
  float boundary=exp(-pow((dist-.33-(fine.r-.5)*.09)/(.055+.04*fast.r),2.))*rip;
  float gas_density=skin*(.61+.39*rip);
  density+=gas_density*.76;
  emission+=vec3(.95,.99,1.)*hot*5.0;
  emission+=vec3(.24,.36,1.)*ion*.95;
  emission+=vec3(.27,.039,.97)*gas_density*.98;
  emission+=vec3(.47,.19,1.)*boundary*.58;
 }
 float outer=1.-smoothstep(1.04,1.48,radial+(slow.r-.5)*.32);
 // Helical dense matter carries discontinuities and silhouettes into the
 // foreground; it is part of the same density field, not a composited line.
 float phase=atan(p.z,p.x)-y*.63+clock*.80;
 float folded=exp(-pow(sin(phase*1.15+(slow.g-.5)*.65)/.20,2.));
 float absorber=folded*exp(-pow((radial-.87-(fine.g-.5)*.28)/.16,2.))*smoothstep(.16,.59,slow.g)*9.0;
 float gate=outer*power;
 return vec4(emission*gate,(density+absorber+.035)*gate);
}
vec4 integrate_sample(vec4 accum,vec4 medium,float dz){
 float sigma=max(.0001,medium.a);
 float attenuation=exp(-sigma*dz);
 float integral=(1.-attenuation)/sigma;
 accum.rgb+=(1.-accum.a)*medium.rgb*integral;
 accum.a+=(1.-accum.a)*(1.-attenuation);
 return accum;
}
vec4 shafts(){
 float power=column*(1.-hush);vec2 o=core;
 if(age>=0.){
  power=(1.-exp(-age*90.))*exp(-age*3.6)*(1.-smoothstep(.34,.92,age));
  o=origin;
 }
 if(power<.003)return vec4(0.);
 float radius=(36.+power*230.)*scope;
 vec2 q=world-o;
 float yy=q.y/max(1.,radius);
 float xx=q.x/radius-.055*sin(yy*.24+clock*.6);
 if(abs(xx)>1.55||abs(q.y)>1520.*scope)return vec4(0.);
 float zmax=sqrt(max(0.,2.4025-xx*xx));
 // View comes from negative Z. Each depth half is integrated front to back.
 float z0=rear?0.:-zmax;float z1=rear?zmax:0.;
 float dz=(z1-z0)/24.;
 vec4 accum=vec4(0.);
 for(int i=0;i<24;i++){
  float z=z0+(float(i)+.5)*dz;
  vec4 medium=column_sample(vec3(xx,yy,z),power);
  accum=integrate_sample(accum,medium,dz);
 }
 return accum;
}
vec4 detonation_sample(vec3 x,float a,float envelope){
 float r=length(x);
 vec3 dir=x/max(.01,r);
 vec3 macro=gas(dir*.32+vec3(.17,a*.014,.31));
 vec3 micro=gas(dir*.91+vec3(.27,.11,.63));
 vec3 eddy=gas(x*.61-vec3(a*.073,-a*.02,a*.043));
 // The release is anisotropic. Several coherent current-density lobes
 // share one expansion front and internal radiation, with dark gaps.
 float beam=0.;
 beam+=pow(max(0.,dot(dir,normalize(vec3(-1.,-.09,.05)))),18.);
 beam+=pow(max(0.,dot(dir,normalize(vec3(-.84,-.56,-.22)))),26.)*.90;
 beam+=pow(max(0.,dot(dir,normalize(vec3(-.78,.61,.31)))),24.)*.91;
 beam+=pow(max(0.,dot(dir,normalize(vec3(-.24,-.97,.09)))),27.)*.58;
 beam+=pow(max(0.,dot(dir,normalize(vec3(-.35,.93,-.18)))),22.)*.68;
 float anisotropy=smoothstep(.27,.68,micro.g*.68+macro.g*.32);
 float filament=clamp(beam*.84+anisotropy*.68,0.,1.);
 float cut=smoothstep(.39,.69,micro.r);
 float jet=filament*(1.-cut*.82);
 float front=1.+(macro.r-.5)*.34+(macro.g-.5)*.17+jet*.61;
 float e=r-front;
 float compression=exp(-pow((e+.11)/(.092+.027*eddy.r),2.));
 float shock=exp(-pow(e/(.037+.017*macro.g),2.));
 float inner=1.-smoothstep(-.09,.025,e);
 float hot_core=exp(-r*r*5.7)*exp(-a*2.7);
 float sheet=inner*smoothstep(.11,.26,r)*exp(-pow((e+.27)/.37,2.));
 float rifts=pow(clamp(eddy.g*1.32,0.,1.),1.9);
 float dark=cut*inner*smoothstep(.16,.43,r);
 // The ejected conductive jet is still part of the continuous 3D volume.
 // Cold ejecta absorb the view; hot compressed regions have independent emission.
 float opacity=(compression*(.70+jet*4.2)+shock*(.35+jet*1.35)
   +sheet*(.22+dark*2.25+jet*1.20)+hot_core*.14)*envelope;
 float temp=mix(1.25,.73,smoothstep(.12,1.42,a));
 float heat=clamp((shock*.89+compression*.65+sheet*jet*.31)*temp,0.,1.5);
 vec3 hue=spectrum(heat);
 vec3 emit=vec3(.96,.99,1.)*hot_core*6.8;
 emit+=hue*(shock*(1.12+jet*7.5)+compression*(.49+jet*5.2));
 emit+=vec3(.32,.065,.97)*sheet*pow(jet,1.6)*(1.35+2.65*rifts);
 return vec4(emit*envelope,opacity);
}
vec4 detonation(){
 if(age<0.||age>3.25)return vec4(0.);
 float a=age;
 float rworld=(90.+510.*(1.-exp(-a*2.7))+148.*a)*scope;
 float env=exp(-a*.72)*(1.-smoothstep(1.72,2.95,a));
 vec2 centre=origin+vec2(-rworld*.16-a*222.*scope,-rworld*.025);
 vec2 p=(world-centre)/vec2(rworld*1.07,rworld*.64);
 float r2=dot(p,p);
 if(r2>2.65)return vec4(0.);
 float max_z=sqrt(max(0.,2.65-r2));
 float z0=rear?0.:-max_z;float z1=rear?max_z:0.;
 float dz=(z1-z0)/32.;
 vec4 accum=vec4(0.);
 for(int i=0;i<32;i++){
  float z=z0+(float(i)+.5)*dz;
  accum=integrate_sample(accum,detonation_sample(vec3(p,z),a,env),dz);
 }
 return accum;
}
void fragment(){
 vec4 result=over(shafts(),detonation());
 float radiance=max(result.r,max(result.g,result.b));
 float scale=1./(1.+radiance*.37);
 result.rgb*=scale;
 float whitehot=smoothstep(1.45,3.05,radiance);
 result.rgb=mix(result.rgb,vec3(min(1.0,radiance*.71)),whitehot*.68);
 if(rear){
  vec2 uv=(world+vec2(200.,0.))/vec2(1500.,750.);
  float inside=float(all(greaterThanEqual(uv,vec2(0.)))&&all(lessThanEqual(uv,vec2(1.))));
  float gate=inside*(1.-texture(platform_tex,clamp(uv,0.,1.)).a*.98);result*=gate;
 }
 COLOR=result;
}
