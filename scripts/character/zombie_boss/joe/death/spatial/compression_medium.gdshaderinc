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

// 高斯截面同时用于光丝和尘带，允许中心两侧的有符号距离。
float gaussian(float offset){
 return exp(-offset*offset);
}

vec4 compression_medium(vec3 p){
 float pre=1.-smoothstep(-.12,.18,launch_age);
 float f=clamp(compression,0.,1.);
 float late=final_charge*(1.-smoothstep(-.28,.02,age));
 float power=(.22*draw_amount+.95*f)*pre+.82*late;
 if(power<.003)return vec4(0.);
 vec3 x=p/max(.01,scope);
 float r=length(x);
 float R=mix(240.,55.,f);
 // 主电环与裂隙的最大支撑范围，远处的射线步无需读取噪声图集。
 if(r>max(R*1.46+82.,mix(100.,360.,fissure*pre)))return vec4(0.);
 float rr=length(x*vec3(1.,.93,1.12));
 vec3 fine=vec3(0.);
 bool noise_ready=false; // Only the active coil uses this density sample.
 float throat=mix(26.,15.,pinch);
 // 停声前把散光压回胸口的一个电点，让下颌、衣领和胸甲在暗场中显出来。
 throat=mix(throat,8.,hush);
 float core_density=gaussian(rr/throat);
 float inner=gaussian(rr/(throat*2.1))*(1.-.76*hush);
 float radiance=(.22+1.15*f+.8*pinch+.9*late+.45*stress)*power;
 vec3 J=vec3(.94,.98,1.)*core_density*4.9*radiance+
    vec3(.085,.46,1.)*inner*1.65*radiance;
 float sigma=core_density*.12+inner*.08;
 // 三道倾角不同的电环从胸前收拢。亮弧沿断口流动，近弧和远弧各自接受平台遮挡。
 for(int i=0;i<3;i++){
  float k=float(i); // 三个线圈的相位差。
  float phase=fract(clock*.43+f*.62+k*.333); // 一个吸入脉冲内的进度。
  float radius=mix(R*1.46+31.,23.,phase*phase); // 接近胸口时加速收拢。
  if(abs(r-radius)>54.)continue;
  if(!noise_ready){fine=medium_noise(x*.007+vec3(clock*.08,-clock*.12,.19));noise_ready=true;}
  float azimuth=k*2.0944+clock*.23; // 三个环面的横轴绕视线缓转。
  vec2 along=vec2(cos(azimuth),sin(azimuth)); // 屏面内的环长轴。
  vec2 across=vec2(-along.y,along.x); // 环在屏面内的短轴方向。
  float cross_axis=dot(x.xy,across); // 环面倾转前的横截面坐标。
  vec2 plane=vec2(dot(x.xy,along),cross_axis*.63+x.z*.777); // 环面内坐标。
  float height=cross_axis*.777-x.z*.63; // 离开环面中心的距离。
  float angle=atan(plane.y,plane.x+.0001); // 圆周位置，驱动电荷沿环走动。
  float current=cos(angle*(2.+k)+k*.9-clock*(1.9+k*.36)); // 沿环传播的电流波峰。
  float arc=smoothstep(-.71,.32,current); // 一段完整亮弧和有呼吸感的断口。
  float offset=length(plane)-radius; // 离环中心线的径向距离。
  float gate=sin(phase*3.14159265)*power*(.60+.40*f); // 每轮吸入的淡入淡出。
  float vapor=gaussian(offset/(11.+5.*f))*gaussian(height/(12.+3.*f)); // 弧外的靛色电晕。
  float wire=gaussian(offset/(4.8+2.*f))*gaussian(height/8.5); // 压缩边界的细亮芯。
  vec3 wire_color=mix(vec3(.26,.59,1.),vec3(.83,.96,1.),smoothstep(.36,.94,current)); // 强电流转为蓝白热芯。
  J+=gate*arc*(vec3(.046,.18,.93)*vapor*(.7+fine.g)+wire_color*wire*(3.9+pinch));
  sigma+=vapor*gate*(.12+.37*arc);
 }
 // Four spatially oriented, tapering fissures. Dark material occupies
 // the center of each tear; emission lies on the surrounding boundary.
 float tear_amount=fissure*pre;
 if(tear_amount!=0.){
 for(int i=0;i<4;i++){
  float angle=float(i)*1.5707963+.68+f*.16;
  vec3 axis=normalize(vec3(cos(angle),sin(angle),sin(angle*2.1)*.25));
  float d=dot(x,axis);
  float extent=mix(65.,320.,tear_amount);
  float gate=smoothstep(-4.,15.,d)*(1.-smoothstep(extent*.78,extent,d))*tear_amount;
  if(gate==0.)continue; // All three fissure terms are multiplied by gate.
  float u=clamp(d/max(extent,1.),0.,1.);
  vec3 off=x-axis*d;
  float w=(9.+31.*pow(max(.001,sin(u*3.14159)),.68))*tear_amount;
  float depth=length(off);
  float rim=exp(-pow((depth-w*.66)/max(3.,w*.25),2.));
  float cavity=1.-smoothstep(w*.43,w*.74,depth);
  J+=vec3(.049,.38,1.)*rim*gate*3.1;
  J+=vec3(.74,.93,1.)*exp(-pow((depth-w*.82)/max(2.,w*.1),2.))*gate*2.1;
  sigma+=cavity*gate*14.0;
 }
 }
 float clamp_gain=1.-.70*hush;
 // Darkness at the interruption is not total: the trapped core remains.
 return vec4(J*clamp_gain,sigma*clamp_gain);
}
