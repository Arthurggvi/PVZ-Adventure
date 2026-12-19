// 驾驶舱实物投影，顶点依风挡弧度弯曲，进入同一相机及倒影通道。
shader_type spatial;
render_mode unshaded,depth_draw_never,cull_disabled,fog_disabled;
#include "res://shaders/adventure/midnight_city/world3d_radiance_encoding.gdshaderinc"
uniform vec3 meter; // 千米每小时、秒和失守进度。

void vertex(){
    VERTEX.z-=VERTEX.x*VERTEX.x*.184;
}

// 每个数字从上、右上、右下、下、左下、左上和中横七支发光管组成。
const int dial[10]=int[10](63,6,91,79,102,109,125,7,127,111);
float tube_digit(vec2 p,int n){
    if(abs(p.x)>9. || abs(p.y)>14.){return 0.;}
    int mask=dial[clamp(n,0,9)];
    float x=abs(p.x),y=abs(p.y);
    int upright=p.x<0.?(p.y<0.?32:16):(p.y<0.?2:4);
    int crossbar=y<5.8?64:(p.y<0.?1:8);
    float h=max(abs(x-6.)+max(abs(y-5.7)-2.9,0.),.0);
    float w=min(y,abs(y-11.45))+max(x-3.25,0.);
    return 1.-smoothstep(.94,2.19,min((mask&upright)!=0?h:6.,(mask&crossbar)!=0?w:6.));
}

// 从风挡后缘投射，左右刻度分别标出常速和超车区间。随失速切红、偏转后熄灭。
void fragment(){
    vec2 pos=UV*vec2(126.,151.);
    float clock=meter.y;
    float loss=meter.z;
    vec2 p=pos-vec2(63.,66.);
    float sway=.77*sin(clock*1.91);
    p.y-=sway;
    p.x+=p.y*.11;
    float dist=length(p);
    float theta=atan(p.x,-p.y+.001);
    float arc=1.-smoothstep(2.29,2.36,abs(theta));
    float needle=clamp(meter.x/210.,0.,1.)*4.55-2.275;
    float charge=1.-smoothstep(needle-.04,needle+.04,theta);
    float ticks=1.-smoothstep(.18,.33,abs(fract(theta*6.08+.5)-.5));
    float ring=exp(-abs(dist-46.)*.95)*(.31+charge*1.34)+ticks*smoothstep(39.,40.,dist)*(1.-smoothstep(43.,44.,dist))*(.25+charge*.65);
    ring+=exp(-abs(dist-51.)*1.29)*(.13+.41*step(.84,fract(theta*1.37)));
    ring+=2.5*exp(-abs(theta-needle)*28.-abs(dist-46.)*.45);
    float beam=1.-smoothstep(1.,8.,abs(p.x)-(.64*max(0.,72.-p.y)+2.));
    beam*=smoothstep(4.,46.,p.y)*(1.-smoothstep(69.,76.,p.y));
    float cone=beam*(.19+.1*cos(p.x*.53+p.y*.17))+.22*exp(-abs(dist-45.)*.104);
    float base=exp(-length((p-vec2(0.,70.))*vec2(.12,.37)));
    float scan=.9+.1*sin(pos.y*2.15-clock*7.);
    float value=clamp(meter.x,.0,999.);
    vec2 q=p*vec2(1.04,.97)+vec2(0.,2.);
    q.x+=step(value,99.)*9.;
    float glyph=(value>=100.?tube_digit(q+vec2(18.,0.),int(value*.01)):0.)+tube_digit(q,int(mod(floor(value*.1),10.)))+tube_digit(q-vec2(18.,0.),int(mod(value,10.)));
    float slats=step(.29,fract((p.x+.35*p.y)*.208))*(1.-smoothstep(13.,15.,abs(p.x)))*(1.-smoothstep(1.,2.6,abs(p.y-19.)));
    vec3 lumen=mix(vec3(.04,.97,1.),vec3(.53,.21,1.),smoothstep(.82,2.31,theta));
    lumen=mix(lumen,vec3(1.,.09,.024),smoothstep(.0,.128,loss));
    vec3 light=lumen*(ring*arc+cone+slats*.67+base*1.46)+glyph*(lumen*.6+vec3(.72));
    float surface=.63*(1.-smoothstep(33.,48.,dist));
    float visible=1.-smoothstep(.18,.39,loss);
    float peak=max(light.x,max(light.y,light.z));
    ALBEDO=rad_encode(vec3(.003,.015,.029)+light*.85*scan);
    ALPHA=clamp((surface+peak*.95)*visible,.0,.93);
}
