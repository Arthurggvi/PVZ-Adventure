shader_type canvas_item;
render_mode unshaded,blend_add;
uniform float clock=0.;
uniform bool rear=false;
uniform sampler2D platform_tex:filter_linear,repeat_disable;
varying vec2 world;
varying vec4 energy;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,0.,1.)).xy;energy=COLOR;}
void fragment(){
 float cross=abs(UV.y*2.-1.);
 float u=UV.x;
 // A white conducting core, a turbulent violet-blue ion sheath, and a
 // broad, soft air-scattering envelope. The silhouettes remain irregular.
 float grain=sin(u*89.+clock*19.+sin(u*31.-clock*7.)*1.4);
 float width=.10+.04*grain;
 float hot=exp(-pow(cross/max(.045,width),2.));
 float ion=exp(-pow(cross/.34,2.))*(.74+.26*sin(u*51.-clock*17.));
 float bloom=pow(max(0.,1.-cross),2.5);
 vec3 tint=mix(vec3(.29,.43,1.),vec3(.52,.78,1.),energy.g);
 vec3 rgb=hot*vec3(2.6,3.25,3.65)+ion*tint*1.22+bloom*vec3(.21,.29,.83);
 // Narrow filament texture, restrained to the volume of each ribbon.
 rgb+=pow(max(0.,1.-abs(cross-.29)*11.),3.)*vec3(.19,.44,.87)*.52;
 float a=energy.a*max(hot,max(ion*.83,bloom*.52));
 if(rear){
  vec2 uv=(world+vec2(200.,0.))/vec2(1500.,750.);
  float inside=float(all(greaterThanEqual(uv,vec2(0.)))&&all(lessThanEqual(uv,vec2(1.))));
  vec2 ray=(uv-vec2(.58,.43))*vec2(960.,480.);
  float impact=39./sqrt(1.-2./39.)*length(ray)/length(vec2(637.5,length(ray)));
  float horizon=smoothstep(5.23,5.35,impact);
  a*=inside*horizon*(1.-texture(platform_tex,clamp(uv,0.,1.)).a);
 }
 COLOR=vec4(rgb*energy.r,a);
}

