shader_type canvas_item;
render_mode unshaded, blend_add;
// 解析地面压力波；无屏幕采样、粒子贴图或离屏缓冲。
uniform float action_time = -20.0; // 完整动作时间，单位秒
uniform vec2 foot = vec2(900.0,590.0); // 锁定的足底世界接触点
uniform vec2 rect_origin = vec2(-300.0,-100.0); // 绘制矩形的世界起点
uniform vec2 rect_size = vec2(1800.0,950.0); // 绘制矩形的世界尺寸
const vec3 VIOLET=vec3(.69,.15,1.0); // 电离光的紫色辐射颜色
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise(vec2 p){
    vec2 f=fract(p),i=floor(p);f=f*f*(3.-2.*f);
    return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
float ring(vec2 delta,float age,float delay,float speed,float gain){
    float a=age-delay;if(a<0.||a>1.45){return 0.;}
    float dist=length(delta/vec2(1.,.31));
    float rough=(noise(delta*.018)-.5)*(17.+65.*a);
    float d=dist-(15.+a*speed)+rough;
    return (exp(-pow(d/(10.+31.*a),2.))*.72+exp(-pow(d/(3.8+6.*a),2.))*.92)*exp(-a*2.7)*gain;
}
void fragment(){
    vec2 p=(rect_origin+UV*rect_size-foot)/1.30208333;
    float a=action_time-8.4;
    vec3 light=vec3(0.);
    if(a>=0.&&a<5.5){
        float core=exp(-dot(p/vec2(85.+110.*a,28.+32.*a),p/vec2(85.+110.*a,28.+32.*a)))*1.9*exp(-a*8.);
        float halo=exp(-dot(p/vec2(240.,108.),p/vec2(240.,108.)))*.96*exp(-pow((a-.018)/.042,2.));
        float waves=ring(p,a,0.,2050.,1.25)+ring(p,a,.13,1350.,.65)+ring(p,a,.42,820.,.28);
        light=core*vec3(1.,.85,1.)+VIOLET*(halo+waves);
    }
    light/=1.+.28*max(vec3(0.),light-.85);
    COLOR=vec4(light,1.);
}
