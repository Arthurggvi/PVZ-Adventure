// 统一世界坐标的紫光照度。一个解析场同时驱动地板和既有演员材质。
uniform vec4 john_light = vec4(-10000.,-10000.,0.,0.);
uniform vec2 john_wake = vec2(0.);
uniform vec4 john_shock = vec4(-10000.,-10000.,-1.,0.);
float john_irradiance(vec2 world){
 float amount=0.;
 if(john_light.w>.001){
  vec2 d=world-john_light.xy;
  float r=max(john_light.z,10.);
  float dist=max(0.,length(d)-r*.82);
  amount=john_light.w*exp(-dist/(52.+r*.45));
  if(john_wake.y>.001){
   float x=max(0.,d.x-r*.2);
   float u=x/max(1.,john_wake.x+r*.6);
   float taper=1.-smoothstep(.20,1.22,u);
   float spread=r*(.62-.32*smoothstep(.2,1.2,u))+12.;
   amount+=john_wake.y*exp(-pow(d.y/spread,2.))*smoothstep(-r*.1,r*.3,d.x)*taper*taper;
  }
 }
 if(john_shock.w>.001&&john_shock.z>=0.){
  vec2 d=world-john_shock.xy;
  float a=john_shock.z;
  float dist=length(vec2(d.x,d.y*1.65));
  float edge=40.+a*830.;
  float ring=exp(-pow((dist-edge)/(38.+a*85.),2.));
  amount+=john_shock.w*ring*exp(-a*2.1);
  amount+=john_shock.w*.34*exp(-dist/(100.+a*145.))*exp(-a*1.1);
 }
 return clamp(amount,0.,2.2);
}
