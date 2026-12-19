// Shared preview-only world-space emergency power and material response.
uniform float em_active=0.;
uniform float em_clock=0.;
uniform vec4 em_banks=vec4(1.);
uniform vec4 em_rows=vec4(0.);
uniform float em_disk_power=1.;
uniform float em_alarm=0.;
uniform float em_instability=0.;
uniform vec4 em_lamps[8];
uniform vec4 storm_fronts[4];
uniform float storm_active=0.;
vec3 storm_radiance(vec2 world){
 if(storm_active<.001)return vec3(0.);
 vec3 sum=vec3(0.);
 for(int i=0;i<4;i++){
  vec4 q=storm_fronts[i];
  vec2 d=world-q.xy;
  float rail=exp(-pow(d.y/52.,2.)-pow((d.x-20.)/173.,2.));
  float impact=exp(-pow(d.x/98.,2.)-pow(d.y/98.,2.));
  float plasma=exp(-pow(d.x/64.,2.)-pow((d.y+72.)/130.,2.));
  sum+=(rail*q.z*.46+impact*q.w*1.6+plasma*q.w*.46)*vec3(.29,.52,1.);
 }
 return sum*storm_active;
}
float em_luma(vec3 c){return dot(c,vec3(.2126,.7152,.0722));}
float em_power(vec2 world){
 float x=clamp((world.x+200.)/1500.,0.,.9999);
 float bank=em_banks.x;
 bank=mix(bank,em_banks.y,smoothstep(.237,.267,x));
 bank=mix(bank,em_banks.z,smoothstep(.487,.517,x));
 bank=mix(bank,em_banks.w,smoothstep(.737,.767,x));
 return mix(1.,bank,em_active);
}
float em_axis(vec4 lamp,int i,vec2 delta){
 float along=max(0.,delta.x*lamp.w);
 return delta.y-sin(em_clock*1.25+float(i)*1.37)*(.245*along);
}
vec3 em_light(vec2 world,vec3 normal,float scale){
 if(em_alarm<.001)return vec3(0.);
 vec3 sum=vec3(0.);
 for(int i=0;i<8;i++){
  vec4 lamp=em_lamps[i];
  vec2 delta=world-lamp.xy;
  float along=max(0.,delta.x*lamp.w);
  float axis=em_axis(lamp,i,delta);
  float width=23.+along*.085;
  float beam=exp(-pow(axis/max(12.,width),2.))*exp(-along/490.)*smoothstep(-12.,19.,delta.x*lamp.w);
  float local=exp(-dot(delta/vec2(126.,78.),delta/vec2(126.,78.)));
  float bounce=exp(-dot(delta/vec2(530.,140.),delta/vec2(530.,140.)))*.055;
  vec3 to_light=normalize(vec3(-delta,95.));
  float diffuse=.22+.78*max(0.,dot(normal,to_light));
  float spec=pow(max(0.,dot(normal,normalize(to_light+vec3(0.,0.,1.)))),10.);
  sum+=lamp.z*(local*.60+beam*.54+bounce)*(diffuse+spec*.28)*vec3(1.,.095,.041);
 }
 return sum*scale*em_active;
}
vec3 em_material(vec3 lit,vec3 art,vec2 world,vec3 normal,float metallic_response){
 float p=em_power(world);
 vec3 ambient=lit*(.027+.973*p);
 float detail=em_luma(art);
 vec3 incident=em_light(world,normal,1.);
 vec3 reflectance=mix(art,vec3(detail),.68);
 vec3 added=incident*(vec3(.042)+reflectance*(.78+.40*metallic_response));
 return ambient+added+storm_radiance(world)*(vec3(.075)+reflectance*(.76+.34*metallic_response));
}
// LDR sprite receivers preserve their own ink, specular edges and original
// material contrast. They do not become unlit black cut-outs in an emergency.
vec3 em_actor_material(vec3 lit,vec3 art,vec2 world,vec3 normal,float metallic_response,float rim){
 float p=em_power(world);
 float value=em_luma(art);
 vec3 incident=em_light(world,normal,1.7);
 float disk_bounce=clamp(em_disk_power,0.,1.2)*em_alarm;
 vec3 ambient=lit*(.032+.968*p);
 ambient+=art*(.057*em_alarm+.045*disk_bounce);
 vec3 face=mix(art,vec3(value),.52);
 vec3 reflection=incident*(.10+face*(.52+.40*metallic_response));
 reflection+=incident*rim*(.26+.38*metallic_response)*sqrt(max(value,.01));
 reflection+=vec3(.19,.055,.027)*disk_bounce*(.18+.65*rim)*sqrt(max(value,.01));
 return ambient+reflection+storm_radiance(world)*(vec3(.12)+face*.63+rim*.33);
}
vec3 em_air(vec2 world){
 if(em_alarm<.001)return vec3(0.);
 vec3 sum=vec3(0.);
 for(int i=0;i<8;i++){
  vec4 l=em_lamps[i];vec2 d=world-l.xy;
  float x=d.x*l.w;float along=max(0.,x);
  float axis=em_axis(l,i,d);
  float w=7.+along*.078;
  float cone=exp(-pow(axis/max(w,1.),2.))*exp(-along/500.)*smoothstep(-6.,12.,x);
  float inner=exp(-pow(axis/max(w*.36,1.),2.))*exp(-along/370.)*smoothstep(-4.,15.,x);
  float dust=.72+.28*sin(world.y*.11+world.x*.014+em_clock*1.8+float(i));
  float core=exp(-dot(d/vec2(8.,5.),d/vec2(8.,5.)));
  float halo=exp(-dot(d/vec2(31.,20.),d/vec2(31.,20.)));
  sum+=l.z*(cone*.16*dust*vec3(1.,.035,.012)+inner*.12*vec3(1.,.10,.04)+core*vec3(3.1,.31,.12)+halo*vec3(.54,.045,.017));
 }
 return sum*em_active;
}
float em_box(vec2 d,vec2 s){
 vec2 p=abs(d)-s;
 return 1.-smoothstep(0.,1.25,max(p.x,p.y));
}
vec4 em_fixture(vec2 world){
 vec4 result=vec4(0.);
 for(int i=0;i<8;i++){
  vec4 l=em_lamps[i];vec2 q=world-l.xy;
  float housing=em_box(q,vec2(15.,8.));
  float bevel=housing-em_box(q,vec2(12.,5.));
  float slit=em_box(q,vec2(9.,3.));
  float hot=clamp(l.z*.85,0.,2.0);
  vec3 rgb=vec3(.024,.012,.009)+bevel*vec3(.15,.055,.027)*(0.3+hot);
  rgb+=slit*mix(vec3(.09,.008,.004),vec3(3.6,.30,.085),hot*.50);
  rgb+=em_box(q-vec2(0.,-2.),vec2(7.,.7))*vec3(1.5,.43,.22)*hot;
  result=mix(result,vec4(rgb,housing),housing);
 }
 result.a*=em_active;
 return result;
}

