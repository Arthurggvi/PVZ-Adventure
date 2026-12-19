shader_type canvas_item;
render_mode unshaded, blend_add;
#include "res://shaders/character/john/earthbreaker_lens.gdshaderinc"
// 每个实例仅绘制瞬时点扩散函数；多次时间采样写入曝光，不存在几何尾迹。
uniform sampler2D orbit_lens : filter_nearest, repeat_disable;
uniform float elapsed = 0.0;
uniform float orbital_clock = 0.0;
uniform float interval = 0.033333;
uniform float velocity_gain = 1.0;
uniform float event_age = -9.0;
uniform float event_strength = 1.0;
uniform float density_gain = 1.0;
uniform float view_width = 640.0;
uniform int samples = 8;
uniform int base_count = 460;
uniform vec2 view_shift = vec2(0.0);
varying vec3 signal_value;
varying vec2 local_pixel;
varying float plane;
const float TAU2=6.283185307;
float hash(float n){ return fract(sin(n*127.1+311.7)*43758.5453); }
float omega(float r){ return 0.34+2.4*pow(7.0/r,1.35); }
vec2 lens(float r, float a){
    vec2 uv=vec2(fract((a+3.14159265)/TAU2),clamp((r-6.0)/36.0,0.0,0.999));
    vec4 b=floor(texture(orbit_lens,uv)*255.0+0.5);
    return (vec2(b.r*256.0+b.g,b.b*256.0+b.a)/65535.0*2.0-1.0)*960.0;
}
void vertex(){
    int group=INSTANCE_ID/(samples*2);
    int sub=INSTANCE_ID-group*samples*2;
    int layer=sub/samples;
    int sample_index=sub-layer*samples;
    float id=float(group)+1.0;
    float dt=sample_index==0?0.0:interval*(float(sample_index)-0.5)/float(samples-1);
    float now=elapsed-dt;
    float phase_time=orbital_clock-dt*velocity_gain;
    float kind=hash(id*4.21);
    float r0=9.0+hash(id*2.7)*22.0;
    float life=1.25+hash(id*5.19)*1.65;
    bool attached=kind<0.46;
    bool close=kind>0.81;
    bool extreme=kind>0.982;
    // 保留原始四边形坐标；无能量的样本使用零面积三角形。
    vec2 quad_vertex=VERTEX;
    VERTEX=vec2(-10000.0);
    signal_value=vec3(0.0);
    local_pixel=vec2(-1.0);
    plane=float(layer);
    if(layer==0||close){
        float clock=attached?now:phase_time;
        float age=mod(clock+hash(id*6.1)*life,life);
        float birth=clock-age;
        float seed=hash(id+floor((clock+hash(id*6.1)*life)/life)*19.3);
        float phase=seed*TAU2+omega(r0)*birth;
        float event_visible=1.0;
        if(group>=base_count){
            // 额外密度来自正在增亮的盘面扇区，不是另一个喷射场。
            float start=-1.05+hash(id*12.7)*0.95;
            age=event_age-dt-start;
            life=0.95+hash(id*7.9)*0.95;
            r0=18.0+hash(id*8.17)*10.0;
            phase=-1.5707963+0.83*start+0.065*(r0-24.0)+(hash(id*6.8)-0.5)*0.52;
            event_visible=smoothstep(0.0,0.10,age)*(1.0-smoothstep(life*0.85,life,age))*clamp(density_gain-1.0,0.0,1.0);
            if(age<0.0||age>life||earthbreaker_active){ event_visible=0.0; }
        }
        float q=clamp(age/life,0.0,1.0);
        float vis=smoothstep(0.0,0.075,q)*(1.0-smoothstep(0.86,1.0,q))*event_visible;
        // 严格为零的曝光不参与叠加历史。
        if(vis!=0.0){
            float radial=attached?0.45:0.8+hash(id*3.7)*3.4;
            float lift=attached?0.0:(extreme?9.2:(close?4.3+hash(id*2.11)*3.5:0.4+hash(id*2.11)*2.3));
            float z=lift*smoothstep(0.0,1.0,q);
            float r=r0+radial*q*q;
            // 震击爆发沿实际轨道上抛与外推，仍在原有固定实例池内。
            z+=earthbreaker.z*20.0*q;
            r+=earthbreaker.z*15.0*q*q;
            float tau=age;
            if(group>=base_count){tau+=0.60*(smoothstep(-1.0,0.8,event_age-dt)-smoothstep(-1.0,0.8,event_age-dt-age));}
            // 切向公转与同一吸积盘角速度相连，透镜修正随离开盘面高度而衰减。
            float a=phase+omega(r0)*tau*(1.0-0.36*radial*q/max(6.0,r));
            a+=earthbreaker.z*2.1;
            float d=39.0+r*0.9702957*sin(a)-z*0.2419219;
            float front=close?smoothstep(1.65,4.45,z)*smoothstep(25.0,35.0,35.0-d+25.0):0.0;
            // 投影无效或对应光层无贡献时才跳过透镜采样。
            if(d>=3.0&&(layer==0?front!=1.0:front!=0.0)){
                vec2 v=637.5*vec2(r*cos(a),r*0.2419219*sin(a)+z*0.9702957)/max(d,3.0);
                vec2 pos=vec2(556.8,206.4)+vec2(0.8910065*v.x-0.4539905*v.y,-0.4539905*v.x-0.8910065*v.y)+lens(r,a)*exp(-z/2.8);
                float size=clamp(22.0/max(d,3.0),0.4,2.4);
                float energy=(attached?0.62:(close?2.65:1.35))*(0.6+hash(id*9.1)*1.1)*vis;
                if(group>=base_count){ energy*=min(event_strength,1.6); }
                energy*=layer==0?1.0-front:front;
                float flick=0.72+0.28*(0.5+0.5*sin(now*28.0+seed*TAU2+2.4*sin(now*9.0+seed)));
                energy*=flick;
                energy*=(1.0-.88*earthbreaker.x)*(1.0+earthbreaker.z*3.6);
                float radius=clamp(size*(extreme?1.65:(close?0.95:(attached?0.62:0.78)))*view_width/960.0,0.46,2.0);
                float scale=0.23;
                float weight=interval*30.0/float(samples-1);
                signal_value=sample_index==0?vec3(0.0,0.0,energy*scale):vec3(energy*weight*scale*exp(-dt/0.073),energy*weight*scale*0.59*exp(-dt/0.235),0.0);
                plane=float(layer);
                local_pixel=pos*vec2(view_width/960.0,view_width/960.0)-view_shift*vec2(view_width,view_width*0.5)+quad_vertex*radius*5.0;
                VERTEX=local_pixel+vec2(0.0,plane*view_width*0.5);
            }
        }
    }
}
void fragment(){
    if(local_pixel.x<0.0||local_pixel.x>view_width||local_pixel.y<0.0||local_pixel.y>view_width*0.5){discard;}
    vec2 p=(UV-0.5)*5.0;
    float g=exp(-0.5*dot(p,p));
    COLOR=vec4(signal_value*g,1.0);
}
