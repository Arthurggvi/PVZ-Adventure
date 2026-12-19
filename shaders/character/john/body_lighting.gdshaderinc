// 约翰全部姿态共享的发光与熔炉反射，复用现有盘面缓冲，不读取屏幕。
#include "res://shaders/adventure/wonderland/furnace_skill_lights.gdshaderinc"
uniform float clock = 0.0;
uniform float phase_overload=0.;
uniform float phase_overload_clock=0.;
uniform vec2 phase_head_local=vec2(-35.,-410.);
uniform vec2 phase_core_local=vec2(-20.,-300.);
uniform bool phase_echo=false;
uniform float phase_echo_age=0.;
vec4 john_phase_echo(vec4 premul,vec2 uv){
 if(!phase_echo)return premul;
 float a=phase_echo_age;
 float j=sin(uv.y*105.+phase_overload_clock*23.)*.5+.5;
 float dissolve=smoothstep(a-.18,a+.10,fract(sin(floor(uv.y*47.)*127.1+floor(uv.x*17.)*311.7)*43758.5453));
 float alpha=premul.a*.82*(1.-a)*dissolve;
 vec3 purple=mix(vec3(.22,.025,.52),vec3(1.,.69,1.),j*.18);
 return vec4(purple*alpha,alpha);
}
uniform float energy = 0.0;
uniform float erasure = 0.0;
uniform float blackout = 0.0;
uniform float light_power = 0.0;
uniform vec2 light_center = vec2(-600.0,-320.0);
uniform float light_radius = 1.0;
uniform bool furnace_enabled = false;
uniform sampler2D furnace_disk : filter_linear, repeat_disable;
vec3 john_shade(vec3 source,vec2 uv,vec2 p,vec2 world,float rim,vec2 eye_uv){
 vec3 rgb=source;
 float violet=clamp((rgb.b-rgb.g-.10)*3.8,0.,1.)*clamp((rgb.r-rgb.g-.035)*4.,0.,1.)*clamp((rgb.b-.42)*3.5,0.,1.)*clamp((max(rgb.r,rgb.b)-.56)*3.4,0.,1.);
 float amber=clamp((rgb.r-rgb.b-.22)*4.,0.,1.)*clamp((rgb.g-rgb.b-.08)*5.,0.,1.)*clamp((rgb.r-.54)*4.,0.,1.);
 float em=max(violet,amber);
 if(furnace_enabled){
  // 盘面能量来自黑洞下方。用实际世界坐标取样，低位金属、轮廓下沿受光最强。
  vec2 duv=clamp((world+vec2(200.,0.))/vec2(1500.,750.)+vec2(0.,.035),0.,1.);
  vec3 disk=texture(furnace_disk,duv).rgb;
  float flux=clamp(.20+disk.r*1.35,.20,1.2);
  float low=smoothstep(-530.,-25.,p.y);
  float lum=dot(source,vec3(.2126,.7152,.0722));
  vec3 reflected=vec3(1.,.47,.135)*(rim*(.19+.55*flux)+(.045+.135*low)*flux)*(.28+.72*lum);
  vec3 ambient=rgb*mix(vec3(.79,.73,.70),vec3(1.02,.91,.82),clamp(flux*.65+low*.27,0.,1.));
  rgb=mix(ambient,rgb,em*.78)+reflected*(1.-em*.75);
 }
 float flow=exp(-pow((fract((uv.x*1.4+uv.y*3.7-clock*.46)+.5)-.5)*5.5,2.));
 float heat=.35+.65*pow(.5+.5*sin(uv.y*65.+clock*3.+sin(uv.x*19.)),2.);
 rgb*=1.-blackout*(.13+.77*em);
 rgb+=violet*(.10+energy*(.28+.7*flow))*vec3(.96,.32,1.0);
 rgb+=amber*(.08+.5*energy)*heat*vec3(1.,.49,.08);
 float d=max(0.,length(p-light_center)-light_radius);
 float l=light_power*exp(-d/(100.+light_radius*.48))*clamp(.55-p.x/650.,.25,1.2);
 float eye=exp(-pow((uv.x-eye_uv.x)/.023,2.)-pow((uv.y-eye_uv.y)/.019,2.));
 rgb=rgb*(1.+.74*l)+l*vec3(.67,.31,.72);
 rgb=mix(rgb,source+vec3(.25,.01,.38)*light_power,eye*clamp(light_power,0.,.93));
 vec3 result=mix(clamp(rgb,0.,1.),vec3(1.),clamp(erasure,0.,1.)); // 原自光、暖炉、眼光及消失公式原样完成。
 if(furnace_skill_count>0){
  vec2 shape=clamp(vec2(p.x/320.,(p.y+275.)/420.),vec2(-.85),vec2(.85)); // 原550像素姿态的浅体积朝向，不改变姿态或顶点。
  vec3 normal=normalize(vec3(shape.x*.55,shape.y*.30+rim*.25,1.)); // 金属侧面与下缘方向；不在逆UV的非一致分支内求屏幕导数。
  vec3 diffuse=vec3(0.),specular=vec3(0.); // 接收器已排除John自己的source owner，只剩其它角色。
  furnace_skill_surface(world,normal,1.,diffuse,specular);
  float material_luma=dot(source,vec3(.2126,.7152,.0722)); // 原画表面明暗作为反射材料，不重新画角色。
  float ink=smoothstep(.025,.24,material_luma); // 保留深色机械缝隙和纹理对比。
  vec3 albedo=mix(source,vec3(material_luma),.42); // 仅外来反射略去烘焙色，底层原John原貌保持。
  vec3 reflection=(diffuse*(vec3(.08)+albedo*.42)+specular*(.28+.35*rim))*ink*(1.-em*.75); // 原紫/琥珀自发光不会被外来蓝光抹掉。
  result=furnace_skill_resolve(result,reflection); // 外来高光平滑压缩，0源时严格走上方原结果。
 }
 if(phase_overload>.001){
  vec2 dhead=(p-phase_head_local)/vec2(82.,89.);
  vec2 dcore=(p-phase_core_local)/vec2(90.,96.);
  float h=exp(-dot(dhead,dhead)),co=exp(-dot(dcore,dcore));
  float pulse=.5+.5*sin(phase_overload_clock*27.+sin(uv.y*61.)*2.);
  float hot=pow(.5+.5*sin(phase_overload_clock*17.+uv.y*33.+sin(uv.x*22.)),3.);
  float slash=exp(-pow(sin(uv.y*82.+uv.x*21.-phase_overload_clock*26.)*6.,2.))*h;
  result+=phase_overload*(violet*vec3(.31,.045,.65)+co*hot*vec3(.8,.27,1.4)+rim*vec3(1.25,.50,1.6)+h*slash*vec3(1.6,.65,2.2));
  result=mix(result,vec3(1.,.93,1.),clamp(phase_overload*h*pulse*.85,0.,.83));
 }
 return result;
}
