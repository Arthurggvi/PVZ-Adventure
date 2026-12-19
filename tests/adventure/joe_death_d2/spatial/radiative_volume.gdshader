shader_type spatial;
render_mode unshaded,cull_front,blend_mix,depth_draw_never,shadows_disabled,fog_disabled;
uniform sampler2D density_atlas:filter_linear,repeat_disable;
uniform float clock=0.;
uniform float age=-10.;
uniform float column=0.;
uniform float hush=0.;
uniform float scope=1.;
uniform bool rear=false;
varying vec3 local_surface;
varying vec3 local_eye;
void vertex(){
 local_surface=VERTEX;
 local_eye=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;
}
vec2 atlas_uv(float z,vec2 xy){
 return (vec2(mod(z,8.),floor(z/8.))*68.+vec2(2.5)+fract(xy)*64.)/544.;
}
vec3 medium_noise(vec3 p){
 float z=fract(p.z)*64.;float k=floor(z);
 return mix(texture(density_atlas,atlas_uv(k,p.xy)).rgb,
 texture(density_atlas,atlas_uv(mod(k+1.,64.),p.xy)).rgb,fract(z));
}
#include "res://tests/adventure/joe_death_d2/spatial/compression_medium.gdshaderinc"
vec3 spectrum(float temperature){
 vec3 col=mix(vec3(.22,.018,.67),vec3(.36,.25,1.),smoothstep(.06,.55,temperature));
 return mix(col,vec3(.96,.99,1.),smoothstep(.56,1.04,temperature));
}
vec4 axial_medium(vec3 p,float power){
 float y=p.y,h=abs(y);
 float extent=(36.+reach_fraction*1510.)*scope;
 if(age>=0.)extent=1510.*scope;
 float endgate=1.-smoothstep(extent*.88,extent,h);
 if(endgate<.001)return vec4(0.);
 vec3 q=medium_noise(vec3(p.x*.004,y*.0012-clock*.30,p.z*.0043));
 vec3 f=medium_noise(vec3(p.x*.014,y*.004-clock*.94,p.z*.013));
 vec3 m=medium_noise(vec3(p.x*.033,y*.006-clock*1.65,p.z*.024));
 float divergence=smoothstep(0.,235.*scope,h);
 float throat=smoothstep(0.,80.*scope,h);
 vec3 light=vec3(0.);float sigma=0.;
 for(int j=0;j<3;j++){
  float k=float(j-1);
  vec2 axis=vec2(k*(24.+126.*divergence+h*.009),k*(27.+52.*divergence)+sin(float(j)*2.2)*19.*divergence)*scope;
  axis.x+=(q.r-.5)*12.*scope*divergence;
  float width=(j==1?95.:66.)*scope*sqrt(max(.04,power))*(.50+.50*throat);
  vec2 v=(p.xz-axis)/max(width,1.);
  float r=length(v),theta=atan(v.y,v.x);
  float seam=pow(abs(sin(theta*4.+q.g*3.4+y*.0022)),9.);
  float ragged=(f.g-.5)*.34+(m.r-.5)*.21+seam*.24;
  float sheath=1.-smoothstep(.68,1.035,r+ragged);
  float hot=1.-smoothstep(.21,.49,r+(m.g-.5)*.18);
  float inner=exp(-pow(r/.74,2.));
  float seam_gate=smoothstep(.30,.63,f.r+.16*seam);
  float tear=exp(-pow((r+.18*f.r-.78)/.083,2.))*seam_gate;
  float transport=.88+.12*pow(abs(sin(y*.019-clock*17.+float(j)*2.)),4.);
  light+=vec3(.96,.99,1.)*hot*(5.9+5.6*jet+1.3*stress)*transport;
  light+=vec3(.30,.16,.98)*inner*1.24;
  light+=vec3(.36,.031,.99)*sheath*(.77+.87*seam_gate);
  light+=vec3(.64,.40,1.)*tear*.80;
  sigma+=sheath*(1.10+.38*seam_gate)+hot*.23;
 }
 float ar=length(p.xz)/max(1.,scope*222.);
 float phase=atan(p.z,p.x)-y*.009+clock*.70;
 float band=exp(-pow(sin(phase+(q.g-.5)*.76)/.16,2.));
 float absorber=band*exp(-pow((ar-.82-(f.r-.5)*.24)/.12,2.));
 absorber*=smoothstep(.18,.65,q.g)*8.8*divergence;
 float gate=power*endgate;
 float crest=exp(-pow((h-extent*.78)/max(30.,extent*.16),2.))*jet;
 light*=1.+2.6*crest+stress*.62;
 return vec4(light*gate,(sigma+absorber)*gate);
}
vec4 launch_wave(vec3 p){
 if(launch_age<0.||launch_age>1.20)return vec4(0.);
 float a=launch_age;
 vec3 v=p/scope;
 v.y+=v.z*.31;
 float radius=25.+790.*(1.-exp(-a*4.2));
 float w=11.+a*24.;
 float r=length(v.xz);
 float shape=exp(-pow((r-radius)/w,2.)-pow(v.y/(20.+a*26.),2.));
 float gain=exp(-a*2.1)*(1.-smoothstep(.76,1.20,a));
 return vec4(vec3(.66,.52,1.)*shape*gain*9.8,shape*gain*.85);
}
vec4 shock_medium(vec3 p,float t,float env){
 float R=(85.+560.*(1.-exp(-t*2.75))+200.*t)*scope;
 vec3 centre=vec3(-t*155.*scope,0.,0.);
 vec3 x=(p-centre)/vec3(R*1.13,R*.70,R*.78);
 float r=length(x);vec3 d=x/max(.001,r);
 if(r>1.65)return vec4(0.);
 vec3 wide=medium_noise(d*.37+vec3(.13,.31,.18));
 vec3 fine=medium_noise(d*.97+vec3(.29,.18,.51));
 vec3 wake_noise=medium_noise(x*.74-vec3(t*.09,t*.025,t*.021));
 float beam=0.;
 beam+=pow(max(0.,dot(d,normalize(vec3(-1.,.05,.11)))),11.);
 beam+=pow(max(0.,dot(d,normalize(vec3(-.84,.52,-.17)))),18.)*.91;
 beam+=pow(max(0.,dot(d,normalize(vec3(-.82,-.56,.27)))),18.)*.96;
 beam+=pow(max(0.,dot(d,normalize(vec3(-.36,.93,.14)))),22.)*.72;
 beam+=pow(max(0.,dot(d,normalize(vec3(-.28,-.95,-.19)))),22.)*.68;
 float branch=clamp(beam*.87+smoothstep(.37,.70,fine.g)*.71,0.,1.);
 float gap=smoothstep(.40,.68,fine.r);
 float filament=branch*(1.-gap*.87);
 float edge=1.+(wide.r-.5)*.35+(wide.g-.5)*.15+filament*.43;
 float signed_r=r-edge;
 float front=exp(-pow(signed_r/(.026+.018*wide.g),2.));
 float shock=exp(-pow((signed_r+.066)/(.067+.025*wake_noise.r),2.));
 float inside=1.-smoothstep(-.02,.008,signed_r);
 float trail=inside*smoothstep(.11,.27,r)*exp(-pow((signed_r+.33)/.34,2.));
 float filament_detail=pow(clamp(wake_noise.g*1.37,0.,1.),1.6);
 float bright=filament*(.58+.42*filament_detail);
 float cold=inside*gap*smoothstep(.12,.45,r)*exp(-pow((signed_r+.20)/.23,2.));
 float hot_core=exp(-r*r*12.)*exp(-t*3.7);
 float temp=mix(1.35,.82,smoothstep(.24,1.65,t));
 vec3 rgb=spectrum(clamp(temp*(front*.82+shock*.64+bright*.22),0.,1.35));
 vec3 emission=vec3(.98,.99,1.)*hot_core*7.4;
 emission+=rgb*(front*(1.40+bright*12.0)+shock*(.55+bright*7.4));
 emission+=vec3(.35,.055,.97)*trail*pow(bright,1.5)*(1.1+2.1*filament_detail);
 float ejecta=pow(clamp(beam,0.,1.),.72)*(1.-gap*.72)*inside;
 float hot_stream=ejecta*smoothstep(.04,.18,r)*exp(-pow((r-.67)/.40,2.));
 emission+=spectrum(.58+.58*hot_stream)*hot_stream*4.8;
 float extinction=front*(.65+bright*2.30)+shock*(.88+bright*5.2)
  +trail*(.10+bright*.55)+cold*4.2+hot_core*.22+hot_stream*1.65;
 return vec4(emission*env,extinction*env);
}
void fragment(){
 bool blasting=age>=0.;
 float power=column*(1.-hush);
 if(blasting)power=0.;
 float envelope=blasting?exp(-age*.63)*(1.-smoothstep(2.25,3.65,age)):0.;
 float charge=(.3*draw_amount+compression)*(1.-smoothstep(-.12,.18,launch_age))+final_charge*(1.-smoothstep(-.28,.02,age));
 bool wave_active=launch_age>=0.&&launch_age<1.2;
 if(power<.003&&envelope<.003&&charge<.003&&!wave_active)discard;
 vec3 ro=local_eye;vec3 rd=normalize(local_surface-local_eye);
 vec3 lo=vec3(-435.*scope,-1570.*scope,-385.*scope);
 vec3 hi=vec3(435.*scope,1570.*scope,385.*scope);
 if(charge>.003){lo=min(lo,vec3(-440.,-440.,-440.)*scope);hi=max(hi,vec3(440.)*scope);}
 if(wave_active){lo=min(lo,vec3(-760.,-200.,-760.)*scope);hi=max(hi,vec3(760.,200.,760.)*scope);}
 if(blasting){
  float radius=(85.+560.*(1.-exp(-age*2.75))+200.*age)*scope;
  vec3 spread=vec3(radius*1.86,radius*1.25,radius*1.34);
  vec3 shift=vec3(-age*155.*scope,0.,0.);
  lo=min(lo,shift-spread);hi=max(hi,shift+spread);
 }
 if(rear)hi.z=0.;else lo.z=0.;
 vec3 safe_rd=vec3(abs(rd.x)<.00001?.00001:rd.x,abs(rd.y)<.00001?.00001:rd.y,abs(rd.z)<.00001?.00001:rd.z);
 vec3 t0=(lo-ro)/safe_rd,t1=(hi-ro)/safe_rd;
 vec3 entry=min(t0,t1),leave=max(t0,t1);
 float start=max(0.,max(entry.x,max(entry.y,entry.z)));
 float finish=min(leave.x,min(leave.y,leave.z));
 if(finish<=start)discard;
 float delta=(finish-start)/64.;
 float scale=blasting?max(100.,(85.+560.*(1.-exp(-age*2.75))+200.*age)*scope):max(50.,scope*110.);
 float ds=delta/scale;
 vec3 L=vec3(0.);float trans=1.;
 for(int j=0;j<64;j++){
  vec3 p=ro+rd*(start+(float(j)+.5)*delta);
  vec4 sample_value=vec4(0.);
  if(power>.003)sample_value=axial_medium(p,power);
  if(charge>.003)sample_value+=compression_medium(p);
  if(wave_active)sample_value+=launch_wave(p);
  if(blasting&&envelope>.003)sample_value+=shock_medium(p,age,envelope);
  float k=max(.00001,sample_value.a);
  float attenuation=exp(-k*ds);
  L+=trans*sample_value.rgb*((1.-attenuation)/k);
  trans*=attenuation;
  if(trans<.008)break;
 }
 vec3 rgb=vec3(1.)-exp(-max(L,vec3(0.))*1.70);
 float opacity=max(1.-trans,max(rgb.r,max(rgb.g,rgb.b)));
 if(opacity<.004)discard;
 ALBEDO=clamp(rgb/max(opacity,.00001),vec3(0.),vec3(1.));
 ALPHA=clamp(opacity,0.,1.);
}
