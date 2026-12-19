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
#ifdef EM_SWEEP_VERTEX
// Eight lamp directions depend only on the frame clock. Keep the original
// float expression on GPU, publish as flat per-primitive values.
varying flat vec4 em_sweep_a;
varying flat vec4 em_sweep_b;
vec4 em_sweep_group(int first){
 return vec4(sin(em_clock*1.25+float(first)*1.37),
             sin(em_clock*1.25+float(first+1)*1.37),
             sin(em_clock*1.25+float(first+2)*1.37),
             sin(em_clock*1.25+float(first+3)*1.37));
}
#endif
float em_sweep(int i){
#ifdef EM_SWEEP_VERTEX
 return i<4?em_sweep_a[i]:em_sweep_b[i-4];
#else
 return sin(em_clock*1.25+float(i)*1.37);
#endif
}
vec3 storm_radiance(vec2 world){
 if(storm_active<.001)return vec3(0.);
 vec3 sum=vec3(0.);
 for(int i=0;i<4;i++){
  vec4 q=storm_fronts[i];
  if(q.z<=0. && q.w<=0.)continue;
  vec2 d=world-q.xy;
  vec2 rail_d=vec2((d.x-20.)/173.,d.y/52.);
  vec2 impact_d=d/98.;
  vec2 plasma_d=vec2(d.x/64.,(d.y+72.)/130.);
  float rail=exp(-dot(rail_d,rail_d));
  float impact=exp(-dot(impact_d,impact_d));
  float plasma=exp(-dot(plasma_d,plasma_d));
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
// A lamp's attenuation and direction depend on world position, not the receiving normal.
float em_lamp_energy_at(vec4 lamp,vec2 delta,float along,float raw_axis){
 float axis=raw_axis/max(12.,23.+along*.085);
 vec2 l=delta/vec2(126.,78.);
 vec2 b=delta/vec2(530.,140.);
 float beam=exp(-axis*axis-along/490.)*smoothstep(-12.,19.,delta.x*lamp.w);
 return lamp.z*(exp(-dot(l,l))*.60+beam*.54+exp(-dot(b,b))*.055);
}
float em_lamp_energy(vec4 lamp,vec2 delta,int i){
 float along=max(0.,delta.x*lamp.w);
 return em_lamp_energy_at(lamp,delta,along,delta.y-em_sweep(i)*(.245*along));
}
float em_incidence(vec3 normal,vec3 ray,vec3 half_ray){
 float h=max(0.,dot(normal,half_ray));
 float h2=h*h;float h4=h2*h2;
 return .22+.78*max(0.,dot(normal,ray))+.28*h4*h4*h2;
}
vec3 em_light(vec2 world,vec3 normal,float scale){
 if(em_alarm<.001)return vec3(0.);
 float total=0.;
 for(int i=0;i<8;i++){
  vec4 lamp=em_lamps[i];if(lamp.z<=.0001)continue;
  vec2 delta=world-lamp.xy;
  float e=em_lamp_energy(lamp,delta,i);
  if(e<=.00002)continue; // Less than one LDR code even with all eight lamps combined.
  vec3 ray=normalize(vec3(-delta,95.));
  total+=e*em_incidence(normal,ray,normalize(ray+vec3(0.,0.,1.)));
 }
 return total*scale*em_active*vec3(1.,.095,.041);
}
// Scene receivers and participating air share world coordinates and sweep.
 // Each original contribution and accumulation order remains independent.
void em_scene_light(vec2 world,vec3 wall_normal,vec3 deck_normal,bool has_wall,bool has_deck,
                    out vec3 wall,out vec3 deck,out vec3 air){
 wall=vec3(0.);deck=vec3(0.);air=vec3(0.);
 if(em_alarm<.001)return;
 float a=0.,b=0.;
 vec3 sum=vec3(0.);
 for(int i=0;i<8;i++){
  vec4 l=em_lamps[i];if(l.z<=.0001)continue;
  vec2 d=world-l.xy;
  float x=d.x*l.w;float along=max(0.,x);
  float axis=d.y-em_sweep(i)*(.245*along);
  if(has_wall||has_deck){
   float e=em_lamp_energy_at(l,d,along,axis);
   if(e>.00002){
    vec3 ray=normalize(vec3(-d,95.));
    vec3 half_ray=normalize(ray+vec3(0.,0.,1.));
    if(has_wall)a+=e*em_incidence(wall_normal,ray,half_ray);
    if(has_deck)b+=e*em_incidence(deck_normal,ray,half_ray);
   }
  }
  float w=7.+along*.078;
  float c=axis/max(w,1.);float k=axis/max(w*.36,1.);
  float cone=exp(-c*c-along/500.)*smoothstep(-6.,12.,x);
  float inner=exp(-k*k-along/370.)*smoothstep(-4.,15.,x);
  float dust=.72+.28*sin(world.y*.11+world.x*.014+em_clock*1.8+float(i));
  float core=exp(-dot(d/vec2(8.,5.),d/vec2(8.,5.)));
  float halo=exp(-dot(d/vec2(31.,20.),d/vec2(31.,20.)));
  sum+=l.z*(cone*.16*dust*vec3(1.,.035,.012)+inner*.12*vec3(1.,.10,.04)+core*vec3(3.1,.31,.12)+halo*vec3(.54,.045,.017));
 }
 wall=a*em_active*vec3(1.,.095,.041);
 deck=b*em_active*vec3(1.,.095,.041);
 air=sum*em_active;
}
vec3 em_resolve_material(vec3 lit,vec3 art,float supply,vec3 incident,vec3 storm,float metallic_response){
 vec3 ambient=lit*(.027+.973*supply);
 vec3 reflectance=mix(art,vec3(em_luma(art)),.68);
 return ambient+incident*(vec3(.042)+reflectance*(.78+.40*metallic_response))
   +storm*(vec3(.075)+reflectance*(.76+.34*metallic_response));
}
vec3 em_material(vec3 lit,vec3 art,vec2 world,vec3 normal,float metallic_response){
 return em_resolve_material(lit,art,em_power(world),em_light(world,normal,1.),storm_radiance(world),metallic_response);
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
float em_box(vec2 d,vec2 s){
 vec2 p=abs(d)-s;
 return 1.-smoothstep(0.,1.25,max(p.x,p.y));
}
vec4 em_fixture(vec2 world){
 vec4 result=vec4(0.);
 for(int i=0;i<8;i++){
  vec4 l=em_lamps[i];vec2 q=world-l.xy;
  if(abs(q.x)>16.25 || abs(q.y)>9.25)continue;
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

