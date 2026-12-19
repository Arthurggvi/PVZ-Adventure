// 三个 pass 共用同一条入射轨迹。视差、遮雨和碰撞在场景坐标里求解。
shader_type spatial;
render_mode unshaded,depth_draw_never,cull_disabled,fog_disabled;
#include "res://shaders/adventure/midnight_city/world3d_radiance_encoding.gdshaderinc"
uniform sampler2D lamps:filter_nearest,repeat_disable;
uniform int pass_id;
uniform sampler2D theatre_lights : filter_nearest,repeat_disable;
uniform int theatre_count=0;
uniform float storm_score=0.;
uniform vec4 squall; // 城市秒、米速、强度、隧道前端 X。
uniform vec4 projector; // 投影 X、投影功率、天空脉冲、接驳桥。
varying flat vec3 flux;
varying vec4 weight;

float field_hash(vec2 p){
    vec3 a=fract(p.xyy*vec3(.1099,.1031,.11369));
    a+=dot(a,a.yzx+19.13);
    return fract((a.x+a.y)*a.z);
}
vec3 from_lamps(vec3 p){
    vec3 rgb=vec3(.068,.126,.23);
    int count=min(8,int(texelFetch(lamps,ivec2(0,7),0).x+.51));
    for(int i=0;i<8;i++){
        if(i>=count){break;}
        vec4 lamp=texelFetch(lamps,ivec2(i,0),0);
        vec4 energy=texelFetch(lamps,ivec2(i,1),0);
        vec3 v=(p-lamp.xyz)/max(lamp.w,.4);
        float r=dot(v,v);
        rgb+=energy.rgb*max(energy.w,.0)*pow(max(0.,1.-r),2.)/(1.+r*8.);
    }
    float x=p.x-projector.x;
    float z=p.z+63.18;
    rgb+=vec3(.004,1.7,3.2)*projector.y*exp(-.021*x*x-.049*z*z);
    rgb+=vec3(.32,.46,.86)*projector.z;
    // 一滴雨在飞过灯体、溅到车盖及水环三个阶段中，均按该帧的空间位置接光。
    if(theatre_count>0 && p.z> -61. && p.z< -47. && p.y<12.5){
        for(int i=0;i<24;i++){
            if(i>=theatre_count) break;
            vec4 focus=texelFetch(theatre_lights,ivec2(i,4),0);
            vec3 end_m=focus.xyz;
            vec3 start_m=texelFetch(theatre_lights,ivec2(i,3),0).xyz;
            vec3 beam=end_m-start_m;
            float f=dot(p-start_m,beam)/max(.001,dot(beam,beam));
            if(f<.016 || f>1.23) continue;
            vec3 offset=p-start_m-beam*f;
            float radius=mix(.134,focus.w,f);
            float falloff=dot(offset,offset)/max(.012,radius*radius);
            if(falloff>3.5) continue;
            vec4 lamp=texelFetch(theatre_lights,ivec2(i,1),0);
            vec3 shine=mix(lamp.rgb,vec3(1.),.36);
            rgb+=shine*lamp.a*exp(-falloff)*2.88;
        }
    }
    rgb+=vec3(.074,.014,.026)*storm_score*smoothstep(54.,62.,-p.z);
    return rgb;
}

void vertex(){
    vec4 id=INSTANCE_CUSTOM;
    vec3 impact=MODEL_MATRIX[3].xyz;
    float clock=squall.x;
    float rate=.77+.56*id.y;
    float t=clock*rate+id.x;
    float cycle=floor(t)+(pass_id==0?1.:0.);
    float dt=fract(t)/rate;
    float rand=field_hash(vec2(id.w*119.,cycle));
    impact.xz+=vec2(rand-.5,field_hash(vec2(id.x*131.,cycle))-.5)*3.3;
    float z=abs(impact.z+53.8);
    bool cargo=z<5.1 && impact.x> -11.23 && (impact.x<9.8 || projector.w>.5);
    bool cab=z<4.73 && impact.x> -14.3 && impact.x<=-11.23;
    bool far=impact.z< -63.2;
    impact.y=cargo?1.958:(cab?3.67-.063*z:.04);
    float down=15.+id.z*8.;
    float aft=squall.y*mix(.34,.61,id.z)+1.4*sin(clock*2.12+impact.z*.451);
    vec3 velocity=vec3(aft,-down,1.8*id.w-1.);
    vec3 pos=impact;
    vec2 q=UV*2.-1.;
    float age=dt/(.138+id.z*.148);
    float alpha=smoothstep(rand*.68,rand*.68+.095,squall.z);
    if(pass_id==0){
        // 雨滴在落地前从上一个周期的末端飞来，快门最后一段紧贴表面消失。
        float span=(.008+.028*id.w)*(far?.9:1.)*(1.+.19*storm_score);
        float before=(1.-fract(t))/rate;
        float width=(.013+.021*id.z)*(far?.84:1.);
        pos-=velocity*(before+UV.y*span);
        pos.x+=q.x*width;
        pos.y+=q.x*width*.44;
        alpha*=smoothstep(.0,.029,before)*(1.-smoothstep(12.,19.,pos.y));
        alpha*=mix(.21,.61,id.w)*(cargo?.42+.27*storm_score:1.);
        alpha*=.68+.32*sin(.55*pos.x-.37*pos.z+id.w*2.);
    }else{
        if(!cargo && !cab){pos.x+=squall.y*dt;}
        alpha*=step(age,1.)*step(-63.15,impact.z)*step(impact.z,-44.3);
        if(pass_id==1){
            pos.x+=q.x*(.175+.18*id.y);
            pos.y+=(1.-UV.y)*(.18+.25*id.z);
        }else{
            pos.xz+=q*vec2(.36,.33);
        }
    }
    // 隧道顶和真实跨线桥从几何位置截掉水束；桥外仍有雨，洞口两侧保持独立。
    float tube=smoothstep(-1.,.65,squall.w-pos.x)*(1.-smoothstep(127.3,129.,squall.w-pos.x));
    alpha*=1.-tube*(1.-smoothstep(61.,66.,-pos.z));
    vec2 cover=texelFetch(lamps,ivec2(4,7),0).xy;
    float over=1.-smoothstep(max(.01,cover.y-.35),cover.y+.55,abs(pos.x-cover.x));
    alpha*=1.-over*(1.-smoothstep(8.,10.,pos.y));
    if(pass_id>0){alpha*=1.-smoothstep(.04,1.,age);}
    // 遮棚边沿会横跨一滴雨的两个端点。只有整滴不可见时才移开顶点。
    if(rand*.68>=squall.z || (pass_id>0 && age>=1.)){pos=vec3(1.,-50.,-51.);}
    flux=alpha>.002?from_lamps(pos):vec3(0.);
    weight=vec4(alpha,age,id.w,id.z);
    VERTEX=pos-MODEL_MATRIX[3].xyz;
}
void fragment(){
    float a=weight.x;
    vec2 q=UV*2.-1.;
    float age=weight.y;
    if(pass_id==0){
        a*=1.-smoothstep(.08,1.,abs(q.x));
        a*=smoothstep(.0,.16,UV.y)*(1.-smoothstep(.24,.99,UV.y));
        float lit=dot(flux,vec3(.23,.67,.10));
        a*=.79+min(.97,lit)+storm_score*.17;
    }else if(pass_id==1){
        // 两束水珠围绕真实脚点散开；高度以抛物线回落。
        float h=4.*age*(1.-age);
        vec2 p=vec2(abs(q.x),1.-UV.y);
        float side=step(.0,q.x);
        float spread=.04+(.38+.47*weight.z)*age;
        float y=h*(.35+.52*weight.w)*mix(1.,.69,side);
        float bead=length((p-vec2(spread,y))*vec2(1.,.58));
        float fan=length((p-vec2(spread*.41,y*.53))*vec2(1.,.75));
        a*=(1.-smoothstep(.021,.098,bead)+.53*(1.-smoothstep(.02,.108,fan)))*.68;
    }else{
        float d=length(q);
        float width=max(fwidth(d)*.72,.038);
        float radius=.077+.84*age;
        float ring=1.-smoothstep(.009,width+.025,abs(d-radius));
        a*=ring*(.126+.141*q.x)+.38*exp(-d*d*13.)*exp(-age*18.);
    }
    if(pass_id>0){a*=1.+.69*storm_score;}
    if(a<.008){discard;}
    ALBEDO=rad_encode(flux*(pass_id==0?1.3:1.84)+vec3(.075,.116,.14));
    ALPHA=clamp(a,0.,.83);
}
