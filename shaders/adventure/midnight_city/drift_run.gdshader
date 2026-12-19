// 合成在卡槽下方。战斗中，焦平面锁在四行种植槽；失守才把镜头推进控制舱。
shader_type canvas_item;
render_mode unshaded,blend_disabled;
uniform sampler2D exposure : hint_screen_texture,filter_linear,repeat_disable;
uniform sampler2D end_title : source_color,filter_linear,repeat_disable;
uniform vec4 drive; // 行程、演出时钟、降雨、洞内比例。
uniform vec4 alarm; // 失守、入侵行、天空放电、压弯。
uniform vec2 breach; // 失守的投影脚点。
uniform vec4 shock; // 踏板着地后各行的秒数。
uniform vec2 feet[4]; // 原生角色脚点。
uniform bool quiet; // 可选特效关停时保留基本失守结果。

float salt(vec2 p){
    vec3 h=fract(p.xyx*vec3(.1031,.11369,.13787));
    h+=dot(h,h.yzx+19.19);
    return fract((h.x+h.y)*h.z);
}

float rain_cloud(vec2 p){
    vec2 base=floor(p);
    vec2 q=fract(p);
    q=q*q*(3.-2.*q);
    return mix(mix(salt(base),salt(base+vec2(1.,0.)),q.x),
               mix(salt(base+vec2(0.,1.)),salt(base+1.),q.x),q.y);
}

// 局地闪电，一条主枝分出两条远端的支路。
float vein(float x,float y,float seed){
    float offset=rain_cloud(vec2(y*12.,seed))*.039+rain_cloud(vec2(y*124.,seed))*.012;
    float r=abs(x-y*.16-offset);
    return exp(-r*41.)*.43+exp(-r*729.)*1.25;
}

vec3 squall(vec3 color,vec2 uv,float clock){
    float sky=1.-smoothstep(.2,.488,uv.y);

    // 环境色来自实际灯具，天气镜头仅保留闪电的远云。
    float bolt=alarm.z;
    if(bolt>.015){
        float wind=uv.x-uv.y*.29;
        float cloud=rain_cloud(vec2(wind*6.1-drive.x*.029,uv.y*3.4-clock*.31));
        float x=uv.x-.39-.28*sin(floor((clock+4.35)/10.76)*4.);
        float arc=vein(x,uv.y,414.)+.58*vein(x+max(uv.y-.076,.0)*.56,uv.y,414.);
        color+=vec3(.64,.82,1.)*bolt*(sky*(arc+cloud*.47)+.087);
    }
    return color;
}

// 舱门卸力时在实际脚点迸出扇形的离散水珠。只计算右侧接驳通道。
vec3 boarding(vec2 p,float rain){
    vec3 spray=vec3(0.);
    for(int i=0;i<4;i++){
        float age=shock[i];
        if(age<0.||age>.46){continue;}
        float row=float(i);
        vec2 origin=feet[i];
        vec2 delta=p-origin;
        float rim=length(delta*vec2(.9,2.3));
        float ripple=exp(-abs(rim-22.-age*167.)*.27);
        float spark=.0;
        for(int j=0;j<16;j++){
            float h=salt(vec2(float(j),row));
            vec2 velocity=vec2(-235.+455.*h,-130.-236.*fract(h*8.41));
            vec2 q=delta-velocity*age-vec2(.0,696.*age*age);
            spark+=1.-smoothstep(.7,2.64,length(q*vec2(1.,.48)));
        }
        spray+=(vec3(.12,.31,.44)*ripple+spark*mix(vec3(1.,.48,.17),vec3(.32,.83,1.),rain))*(1.-smoothstep(.04,.46,age));
    }
    return spray;
}

#include "res://shaders/canvas_frame.gdshaderinc"

void fragment(){
    vec2 uv=game_uv(SCREEN_UV);
    float t=drive.y;
    float loss=alarm.x;
    float rain=smoothstep(.0,.68,drive.z);
    float bank=alarm.w;
    vec2 center=vec2(.467,.657);
    float outside=smoothstep(.0,.155,max(abs(uv.x-center.x)-.306,abs(uv.y-center.y)-.198));
    float edge=clamp(length((uv-.5)*vec2(1.33,1.12)),.0,1.);
    float dive=smoothstep(.035,.318,loss)*(1.-.48*smoothstep(.39,.83,loss));
    float interrupt=smoothstep(.31,.48,loss);
    float hit=exp(-abs(loss-.074)*24.)+.71*exp(-abs(loss-.306)*28.);
    float line=floor(uv.y*73.);
    float jitter=step(.72,salt(vec2(line,floor(t*18.))))*(salt(vec2(line,1.))-.5);
    float closing=smoothstep(.31,.91,loss);
    vec2 ray=uv;
    if(!quiet){
        // 路缝依次传过七根轴；只让远离种植面的部分获得大幅视差。
        float seam=mod(drive.x+12.4+21.,42.);
        float heave=sin(seam*1.17)*exp(-.26*seam);
        float tilt=bank*.019*outside;
        vec2 q=uv-center;
        ray+=vec2(-q.y*.5625,q.x*1.7778)*tilt;
        ray-=q*(outside*(.023+.008*bank));
        ray.y+=heave*(.00075+.0033*outside);
        if(loss>=.0){
            ray=ray*(1.-.414*dive)+(.43*breach+vec2(-.028,-.018))*dive;
            ray+=hit*vec2(.012*sin(113.*t),.016*cos(88.*t));
            ray.x+=jitter*(hit*.04+closing*.011);
        }
    }
    ray=clamp(ray,vec2(.001),vec2(.999));
    vec3 c=textureLod(exposure,game_sample(ray),0.).rgb;
    if(!quiet){
        float fringe=outside*edge*edge*.00145+hit*.005+closing*.003;
        c.r=textureLod(exposure,game_sample(ray+vec2(fringe,0.)),0.).r;
        c.b=textureLod(exposure,game_sample(ray-vec2(fringe,0.)),0.).b;
        if(rain>.001){c=squall(c,uv,t);}
        c=mix(c,c*vec3(.51,.76,.94)+vec3(.028,.017,.083),drive.w*.71);
        vec2 screen_point=ray*vec2(1422.,800.);
        if(ray.x>.78 && ray.y>.37){c+=boarding(screen_point,rain);}
    }
    if(loss>=0.){
        float mono=dot(c,vec3(.2126,.7152,.0722));
        float siren=.46+.54*cos(loss*27.);
        float hot=exp(-length((uv-breach)*vec2(4.,2.4)));
        float gap=mix(.5,.003,smoothstep(.38,.594,loss));
        float slit=abs(uv.y-.5);
        c=mix(c,vec3(.86,1.,1.13)*mono,interrupt*.81);
        c+=vec3(.92,.034,.006)*(hot+.22*edge)*siren*smoothstep(.0,.082,loss)*(1.-closing);
        if(!quiet){
            float tear=exp(-abs(uv.y-fract(loss*7.)) *86.);
            c+=hit*vec3(.38,.095,.034);
            c+=interrupt*(.042*salt(vec2(floor(uv.x*800.),line+t))+.21*tear);
            c*=.935+.065*cos(uv.y*1508.);
        }
        // 监视器收成一条冷色余辉，雨声和远处城市仍在。
        vec3 dark=c*.13*vec3(.34,.66,.95)+vec3(.006,.011,.027);
        float frame=1.-smoothstep(gap,gap+.022,slit);
        c=mix(dark,c,frame*(1.-smoothstep(.568,.627,loss)));
        float pulse=smoothstep(.49,.60,loss)*(1.-smoothstep(.60,.76,loss));
        c+=vec3(.56,.94,1.)*pulse*exp(-slit*322.)*exp(-abs(uv.x-.5)*6.);
        float title=smoothstep(.568,.687,loss);
        vec2 mark=(uv-.5)*vec2(1.69,2.67)*(1.+.065*closing)+.5;
        if(!quiet){mark.x+=jitter*(1.-title)*.12;}
        if(max(abs(mark.x-.5),abs(mark.y-.5))<.5){
            vec4 ink=texture(end_title,mark);
            c=mix(c,ink.rgb,ink.a*title);
        }
        c*=1.-.63*smoothstep(.916,1.,loss);
    }
    COLOR=vec4(clamp(c,vec3(.0),vec3(1.)),1.);
}
