shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec2 rect_origin;
uniform vec2 rect_size;
uniform vec2 core;
uniform float clock = 0.;
uniform float motion_clock = 0.; // 蓄力期间噪声保持真实频率。
uniform float height = 0.;
uniform float charge = 0.;
float g(float x){return exp(-x*x);}
float s(float x){return clamp(x,0.,1.);}
float n(vec2 p,int k){vec4 c=texture(noise_tex,(p+.5)/512.);return k==0?c.r:k==1?c.g:k==2?c.b:c.a;}
void fragment(){
 vec2 p=(rect_origin+UV*rect_size)*320./550.;vec2 c=core*320./550.;float t=clock;float age=t-5.10;float q=charge;vec3 rgb=vec3(0.);float alpha=0.;
 float dist=length(p-c);float noise=n(p*vec2(.6,.7)+vec2(motion_clock*23.,-motion_clock*16.),1);float noise2=n(p*vec2(1.4,.9)+vec2(-motion_clock*55.,motion_clock*28.),2);
 float strain=smoothstep(.15,1.,q);float end=smoothstep(.65,1.,q);
 if(q>0.){
  float f=g((dist-100.-36.*noise)/(34.+13.*end))*s((noise-.20)*1.6);
  rgb+=f*vec3(.47,.12,.8)*strain*.7;
  alpha=.25*strain*(1.-g(dist/170.));
  rgb+=g(dist/105.)*vec3(.18,.04,.32)*strain;
 }
 if(t>=4.70&&t<5.10){float u=s((t-4.70)/.40);float dy=p.y+height*320./550.;float up=max(0.,-dy);float width=(30.+u*115.)*(1.-.48*s(up/460.));float wall=exp(-pow(abs((p.x+21.*noise-9.)/(width+1.)),4.))*s((noise-.23)*2.1)*exp(-up/(72.+u*360.))*s(-dy/15.);rgb+=wall*u*vec3(1.10,.52,1.45)*2.2;}
 if(age>=0.&&age<3.65){
  float ground=length(vec2(p.x,p.y/.35));
  for(int i=0;i<3;i++){float delay=i==0?0.:i==1?.16:.51;float v=i==0?1500.:i==1?1020.:580.;float powr=i==0?1.:i==1?.56:.22;float a=age-delay;if(a>=0.&&a<1.15){float d=ground-(23.+v*a)+(noise-.5)*(42.+95.*a)+p.x*.16;float f=g((d+19.)/(16.+48.*a))*s((noise2-.13)*1.75);rgb+=vec3(1.08,.55,1.35)*f*2.4*powr*exp(-a*2.9)+vec3(.8,.5,1.)*g(d/7.)*noise*powr*exp(-a*4.);}}
  float spread=95.+440.*(1.-exp(-age*2.7)),h=43.+230.*(1.-exp(-age*3.8));
  float den=exp(-pow(abs((p.x-22.*noise)/(spread+1.)),4.)-pow((p.y+h*.42)/(h*.75+1.),2.))*s((noise*.7+noise2*.3-.28)*2.5)*min(1.,age*16.)*exp(-age*.82);
  alpha=max(alpha,den*.43);rgb+=den*s((noise2-.34)*2.5)*exp(-age*1.7)*vec3(.65,.18,1.1)*2.2;
  float emb=exp(-pow(abs(p.x/(230.+85.*age)),4.)-pow(p.y/(20.+10.*noise),2.))*max(0.,noise2-.43)*2.;rgb+=emb*.9*exp(-age*.85)*vec3(.93,.17,1.15);
  // Main pressure tear: asymmetrical broad white-hot faces, then clear dark gaps.
  float main=g((age-.019)/.027);float ax=abs(p.x);float yy=p.y+(p.x<0.?.16:.035)*ax+(noise-.5)*42.;float width=(40.+.14*ax)*(.45+noise);float f=s((width-abs(yy))/(.38*width+1.))*s((760.-ax)/85.);rgb+=f*main*vec3(1.8,1.65,2.0);
  float side=s((noise+.24*noise2-.48)*3.1);float burn=exp(-abs(p.y)/(95.+ax*.19))*side*exp(-age*1.23)*s(ax/100.);rgb+=burn*vec3(.65,.12,.84);
 }
 // Single decisive exposure pulse per teleport (no sustained strobe).
 float jump=g((t-4.2)/.038);float arrive=g((t-4.33)/.04);float exit=g((t-8.75)/.047);
 float flash=jump+arrive+exit+g((t-9.35)/.047);float f=g(dist/(50.+flash*140.));rgb+=f*flash*vec3(1.55,1.3,1.8);
 COLOR=vec4(clamp(rgb,0.,1.),s(alpha));
}
