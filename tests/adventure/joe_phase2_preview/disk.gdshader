shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://shaders/character/john/earthbreaker_lens.gdshaderinc"
// 只读取预计算的光线交点；材质和辐射在游戏中实时计算。
#include "res://tests/adventure/joe_phase2_preview/emergency_light.gdshaderinc"
uniform sampler2D lens0 : filter_nearest, repeat_disable;
uniform sampler2D lens1 : filter_nearest, repeat_disable;
uniform sampler2D disk_field : filter_linear, repeat_enable;
uniform float elapsed = 0.0;
uniform float event_age = -9.0;
uniform float event_strength = 1.0;
uniform float failure = 0.0;
const float PI2 = 6.283185307;
// RG 高八位，B 高低半字节分别为径向和角向低四位，A 为开方能量。
vec4 unpack_ray(vec4 p) {
    vec4 b = floor(p * 255.0 + 0.5);
    float q = (b.r * 16.0 + floor(b.b / 16.0)) / 4095.0;
    float a = (b.g * 16.0 + mod(b.b, 16.0)) / 4095.0 * PI2 - 3.14159265;
    float energy = p.a * p.a * 3.3;
    return vec4(q, a, energy, 0.0);
}
float radius_at(float q) { return 5.2 * exp(q * 2.0898); }
float omega(float r) { return 0.34 + 2.4 * pow(7.0 / r, 1.35); }
vec4 radiate(vec4 p, bool primary) {
    if (p.z < 0.00004) { return vec4(0.0); }
    float q = p.x, az = p.y, r = radius_at(q);
    float band = q * 12.0, k = floor(band);
    float blend = smoothstep(0.68, 1.0, fract(band));
    float w0 = omega(radius_at((k + 0.5) / 12.0));
    float w1 = omega(radius_at((k + 1.5) / 12.0));
    float theta0 = az - w0 * eb_clock(elapsed) + eb_shear(q,az);
    float theta1 = az - w1 * eb_clock(elapsed) + eb_shear(q,az);
    vec2 f0 = texture(disk_field, vec2(fract(theta0 / PI2), clamp(eb_radial(q,az),0.001,0.998))).rg;
    vec2 f1 = texture(disk_field, vec2(fract(theta1 / PI2), clamp(eb_radial(q,az),0.001,0.998))).rg;
    vec2 field = mix(f0, f1, blend) * vec2(3.5,2.1);
    float v = (0.035 + 1.55 * pow(field.x, 1.5)) * (0.40 + 0.92 * field.y);
    float hot = 0.65 * smoothstep(0.0,1.0,(1.0-q)*1.08) + 0.35*smoothstep(0.0,1.0,(v-0.2)/1.65);
    float en = p.z * v * 1.75;
    vec3 rgb = en * vec3(1.12-0.08*hot, 0.10+0.83*pow(hot,1.17), 0.013+0.77*pow(hot,2.6));
    float env = smoothstep(5.5,6.9,r)*(1.0-smoothstep(29.0,42.0,r));
    float depth = clamp(env*(0.92*pow(8.0/r,0.85)+0.12),0.0,0.93);
    if(primary) {
        float center = -1.5707963 + 0.83 * event_age;
        float d = mod(az-center-0.065*(r-24.0)+3.14159265,PI2)-3.14159265;
        float gain = (earthbreaker_active ? 0.0 : event_strength) * exp(-0.5*pow(abs((r-24.0)/(3.7+failure*1.3)),2.0)-0.5*pow(abs(d/(0.24+failure*0.07)),2.0));
        rgb *= 1.0 + gain * vec3(0.72,1.02,1.40);
        float turb = pow(0.5+0.5*sin(az*9.0+q*28.0-elapsed*3.7+1.9*sin(az*3.0+elapsed*1.1)),3.0);
        rgb *= 1.0+failure*0.32*turb;
        rgb.b += rgb.r*failure*0.045*turb;
    }
    if(em_active>.001){
      float sector=pow(.5+.5*sin(az*4.7-q*12.-em_clock*3.4+1.4*sin(az*3.+em_clock*.71)),2.2);
      float turbulence=mix(1.,.28+1.75*sector,em_instability);
      vec3 crimson=vec3(rgb.r, rgb.g*.18+rgb.r*.035, rgb.b*.13);
      rgb=mix(rgb,crimson,em_alarm*.81)*em_disk_power*turbulence;
    }
    return vec4(eb_radiance(rgb,en,q,az), min(0.93,depth*(0.38+0.50*min(v,1.4))));
}
void fragment(){
    vec2 p = (UV-vec2(0.58,0.43))*vec2(960.0,480.0);
    float n = length(p);
    float impact = 39.0/sqrt(1.0-2.0/39.0)*n/length(vec2(637.5,n));
    vec4 a = radiate(unpack_ray(texture(lens0,UV)), true);
    vec4 b = radiate(unpack_ray(texture(lens1,UV)), false);
    float trans = (1.0-a.a)*(1.0-b.a);
    vec3 rgb = a.rgb + (1.0-a.a)*b.rgb;
    float ring = exp(-pow(abs((impact-5.196)/0.063),2.0))*0.073*pow(trans,3.0);
    rgb += ring*mix(vec3(1.0,0.69,0.38),vec3(1.,.055,.028),em_alarm)*mix(1.,em_disk_power,em_active);
    float shadow = 1.0-smoothstep(5.165,5.22,impact);
    float occultation = max(1.0-trans,shadow);
    // Reinhard 打包，RGB 为线性发光量，A 为真实遮挡；不使用 HDR 渲染目标。
    COLOR = vec4(rgb/(1.0+rgb),occultation);
}
