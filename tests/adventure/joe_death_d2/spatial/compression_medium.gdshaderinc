// Localized, source-connected convergence before the axial release.
// A compressed radiative core, crossing field fissures and collapsing
// toroidal layers share the same 3D center. No full-screen star decal.
uniform float draw_amount=0.;
uniform float compression=0.;
uniform float pinch=0.;
uniform float fissure=0.;
uniform float launch_age=-20.;
uniform float jet=0.;
uniform float reach_fraction=0.;
uniform float final_charge=0.;
uniform float stress=0.;

vec4 compression_medium(vec3 p){
 float pre=1.-smoothstep(-.12,.18,launch_age);
 float f=clamp(compression,0.,1.);
 float late=final_charge*(1.-smoothstep(-.28,.02,age));
 float power=(.22*draw_amount+.95*f)*pre+.82*late;
 if(power<.003)return vec4(0.);
 vec3 x=p/max(1.,scope);
 float r=length(x);
 float R=mix(240.,55.,f);
 float rr=length(x*vec3(1.,.93,1.12));
 vec3 fine=medium_noise(x*.007+vec3(clock*.08,-clock*.12,.19));
 float throat=mix(26.,15.,pinch);
 float core_density=exp(-pow(rr/throat,2.));
 float inner=exp(-pow(rr/(throat*2.1),2.));
 float radiance=(.22+1.15*f+.8*pinch+.9*late+.45*stress)*power;
 vec3 J=vec3(.94,.98,1.)*core_density*4.9*radiance+
    vec3(.31,.17,.98)*inner*1.65*radiance;
 float sigma=core_density*.12+inner*.08;
 // Several inward-moving compression waves. A torus has depth and
 // different apparent shape with the existing perspective camera.
 for(int i=0;i<3;i++){
  float k=float(i);
  float phase=fract(clock*(.42+f*.47)+k*.333);
  float radius=mix(R*1.55,25.,phase);
  vec3 v=x;
  v.y+=v.z*(.38+k*.28);
  float ring=exp(-pow((length(v.xz)-radius)/(7.+f*4.),2.)-pow(v.y/(10.+f*8.),2.));
  float gate=sin(phase*3.14159265)*power*(.45+.55*f);
  J+=vec3(.54,.39,1.)*ring*gate*(1.5+fine.g);
  sigma+=ring*gate*.32;
 }
 // Four spatially oriented, tapering fissures. Dark material occupies
 // the center of each tear; emission lies on the surrounding boundary.
 float tear_amount=fissure*pre;
 for(int i=0;i<4;i++){
  float angle=float(i)*1.5707963+.68+f*.16;
  vec3 axis=normalize(vec3(cos(angle),sin(angle),sin(angle*2.1)*.25));
  float d=dot(x,axis);
  float extent=mix(65.,320.,tear_amount);
  float u=clamp(d/max(extent,1.),0.,1.);
  vec3 off=x-axis*d;
  float w=(9.+31.*pow(max(.001,sin(u*3.14159)),.68))*tear_amount;
  float depth=length(off);
  float gate=smoothstep(-4.,15.,d)*(1.-smoothstep(extent*.78,extent,d))*tear_amount;
  float rim=exp(-pow((depth-w*.66)/max(3.,w*.25),2.));
  float cavity=1.-smoothstep(w*.43,w*.74,depth);
  J+=vec3(.45,.11,1.)*rim*gate*3.1;
  J+=vec3(.89,.78,1.)*exp(-pow((depth-w*.82)/max(2.,w*.1),2.))*gate*2.1;
  sigma+=cavity*gate*14.0;
 }
 float clamp_gain=1.-.70*hush;
 // Darkness at the interruption is not total: the trapped core remains.
 return vec4(J*clamp_gain,sigma*clamp_gain);
}
