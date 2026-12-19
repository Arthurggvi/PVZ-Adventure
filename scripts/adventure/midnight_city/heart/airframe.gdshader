// 烤漆、机舱玻璃和防撞闪灯，使用城市的线性光缓冲。
shader_type spatial;
render_mode cull_disabled,unshaded,fog_disabled;
#include "res://shaders/adventure/midnight_city/world3d_radiance_encoding.gdshaderinc"
uniform float seconds;
varying vec3 paint;
varying vec3 local;
void vertex(){
    paint=COLOR.rgb;
    local=VERTEX;
}
void fragment(){
    vec3 N=normalize(NORMAL)*(FRONT_FACING?1.:-1.);
    float rim=pow(1.-clamp(abs(dot(N,VIEW)),0.,1.),3.);
    vec3 r=reflect(-VIEW,N);
    float blink=pow(max(0.,cos(seconds*6.)),42.);
    float sky=.13+.62*max(0.,dot(N,normalize(vec3(.24,.83,.46))));
    vec3 light=paint*paint*sky+vec3(.061,.129,.178)*rim;
    light+=vec3(.11,.21,.28)*pow(max(0.,cos(r.x*12.+seconds*2.)),12.)*(.12+rim);
    if(paint.r>.78 && paint.b<.22){light+=vec3(1.,.015,.006)*(.095+blink*.59);}
    if(paint.b>.9){light+=vec3(1.4,2.,2.8);}
    if(paint.b<.88){
        float street=pow(max(0.,cos(13.*r.x+seconds*.83)),15.);
        float steps=pow(max(0.,cos(62.*r.x+seconds*2.9)),6.);
        float horizon=exp(-abs(r.y+.34)*4.5);
        light+=vec3(.09,.31,.47)*horizon*(street+.45*steps)*(.17+rim);
        light+=vec3(.17,.065,.046)*pow(1.-abs(N.y),5.)*rim;
        light*=.65;
    }
    ALBEDO=rad_encode(light);
}
