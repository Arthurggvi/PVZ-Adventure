// 既有透镜、钢板与轨道绘制共用的控制参数，不创建额外渲染目标。
uniform vec4 earthbreaker = vec4(0.0); // 压暗、向内汇流、黑洞喷发、二次脉冲。
uniform float earthbreaker_age = -20.0; // 落脚后的物理时间，单位秒
uniform bool earthbreaker_active = false; // 本动作是否接管场景演出

float eb_clock(float t) {
    if(!earthbreaker_active){return t;}
    return t+1.6*(1.0-exp(-max(0.0,earthbreaker_age-0.9)*2.0));
}
float eb_radial(float q,float az) {
    if(!earthbreaker_active){return q;}
    return q+earthbreaker.y*0.11*(1.0-q)-earthbreaker.z*0.045*sin(az*3.0+q*12.0-earthbreaker_age*8.0);
}
float eb_shear(float q,float az) {
    if(!earthbreaker_active){return 0.0;}
    return earthbreaker.y*0.35*sin(q*10.0+az*2.0)+earthbreaker.z*0.62*sin(q*14.0-az*3.0+earthbreaker_age*5.0);
}
vec3 eb_radiance(vec3 rgb,float en,float q,float az) {
    if(!earthbreaker_active){return rgb;}
    float wave=exp(-pow((q-(0.06+max(0.0,earthbreaker_age-1.0)*0.49))/0.10,2.0))*earthbreaker.z;
    float turbulent=0.45+0.55*pow(sin(az*7.0+q*17.0-earthbreaker_age*9.0+sin(az*3.0)*1.7),2.0);
    rgb*=1.0-0.84*earthbreaker.x-0.52*earthbreaker.y;
    rgb*=1.0+(earthbreaker.z*1.4+earthbreaker.w*1.9)*turbulent;
    rgb+=en*(earthbreaker.y*0.8*exp(-q*6.0)+wave*2.25+earthbreaker.z*0.46*turbulent)*vec3(0.77,0.19,1.45);
    return rgb;
}
vec3 eb_metal(vec3 metal) {
    if(!earthbreaker_active){return metal;}
    metal*=1.0-0.83*earthbreaker.x-0.48*earthbreaker.y;
    return metal*(1.0+earthbreaker.z*0.72+earthbreaker.w*0.9)+vec3(0.22,0.065,0.35)*earthbreaker.z;
}
vec3 eb_trails(vec3 light) {
    if(!earthbreaker_active){return light;}
    float k=earthbreaker.z;
    return mix(light,vec3(0.85,0.22,1.05)*max(light.r,max(light.g,light.b)),k*.85)*(1.0-.88*earthbreaker.x);
}
