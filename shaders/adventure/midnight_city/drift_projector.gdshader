// 对岸发射阵列。金属悬架、光阑和雾中的扇面都在同一模型内，受实际桥身和车流遮挡。
shader_type spatial;
render_mode unshaded,blend_mix,depth_draw_never,cull_disabled,fog_disabled;
#include "res://shaders/adventure/midnight_city/world3d_radiance_encoding.gdshaderinc"
uniform vec2 signal_data; // 秒、功率。
varying vec3 point;
varying float shape;
void vertex(){
    point=VERTEX;
    shape=COLOR.r;
}
void fragment(){
    float angle=UV.x*6.283185;
    float time=signal_data.x;
    float presence=signal_data.y;
    float h=UV.y;
    vec3 ice=mix(vec3(.042,.19,1.16),vec3(.008,1.25,1.62),.55+.4*cos(time*2.5+point.x*.54));
    vec3 rgb;
    float alpha=1.;
    if(shape>.8){
        if(point.z<-.005){discard;}
        float f=.5+.5*cos(angle*28.+2.2*time+point.y*1.32);
        float rays=pow(.5+.5*sin(angle*18.-time*2.65),7.);
        float gate=exp(-abs(h-fract(time*.51))*54.);
        float fade=1.-smoothstep(.0,1.,h);
        rgb=ice*(.63+.23*f+rays*.73)+vec3(.38,.98,1.4)*gate;
        alpha=(.132+.117*f+.206*rays+.084*gate)*fade*fade+.42*exp(-h*14.);
    }else if(shape>.4){
        float dashes=step(.42,fract(UV.x*28.+time));
        rgb=ice*(.52+.53*dashes)+vec3(.45,.85,.86)*h;
    }else{
        float slits=step(.23,fract(UV.x*42.));
        rgb=vec3(.014,.029,.051)*(.26+.43*slits+h)+vec3(.02,.14,.29)*pow(h,8.);
    }
    ALBEDO=rad_encode(rgb);
    ALPHA=clamp(presence*alpha,.0,1.);
}
