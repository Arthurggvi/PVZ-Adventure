// 湿路面只读取镜面场景，沿路面粗糙度纵向扩散，不参与战斗平台的绘制。
uniform vec4 drift_state; // 当前沿程位置和光效开关。
uniform vec4 drift_key; // 主色和空气浓度。
uniform vec4 drift_fill; // 次色。

// 路面、快门与雨纹均以完整传感器为单位，仅读取镜面纹理时转换到截取的视口。
vec2 road_mirror_uv(vec2 uv, sampler2D mirror){
    vec2 pixels = vec2(textureSize(mirror, 0)); // 视口保持 711 列，较完整镜面少了下方无用的行。
    return vec2(uv.x, uv.y * (400.0 / pixels.y));
}

vec3 drift_reflections(vec2 ground,float wetness,float marking,vec2 uv,sampler2D mirror){
    float slick=smoothstep(.12,.91,wetness); // 沥青上的薄水膜。
    float x=ground.x;
    float wobble=sin(ground.y*26.4+sin(x*2.6)+drift_state.y)*.0016;
    vec2 at=uv+vec2(wobble,.003*sin(x*1.66+ground.y*16.3));
    vec2 stretch=vec2(.0008,.019-.013*slick);
    vec3 reflection=rad_decode(textureLod(mirror,road_mirror_uv(at,mirror),0.).rgb)*.42;
    reflection+=rad_decode(textureLod(mirror,road_mirror_uv(at+stretch,mirror),0.).rgb)*.29;
    reflection+=rad_decode(textureLod(mirror,road_mirror_uv(at-stretch,mirror),0.).rgb)*.29;
    reflection/=1.+max(reflection.r,max(reflection.g,reflection.b))*.375;
    float segment=.5+.5*sin(x*.558+sin(x*.213)*1.85);
    vec3 dye=mix(drift_key.rgb,drift_fill.rgb,segment); // 路侧灯带间的交叉照明。
    float edge=exp(-abs(ground.y+61.7)*.50)+.67*exp(-abs(ground.y+45.2)*.48);
    vec3 reflected=reflection*(.048+slick*.178);
    reflected+=dye*(.011+.017*wetness+.043*edge)*(.37+.63*segment);
    return reflected*(1.-.59*marking)*drift_state.w;
}

// 路面和车体共用行程与进洞信号。弯道只改变行车线和轮迹，轮胎接触阴影仍钉在实际轴线上。
uniform vec4 run_drive; // 米数、时钟、雨量、隧道遮蔽。
uniform vec4 run_alarm; // 制动、失守行、天空放电和压弯。
uniform vec2 run_emitter; // 同步发射阵列的沿路镜像。

float banked_line(vec3 pos){
    float bank=run_alarm.w;
    return pos.z+bank*(.53-.031*pos.x-.00128*pos.x*pos.x);
}

vec3 passing_road(vec3 light,vec3 pos,vec2 ground,float wet){
    float storm=run_drive.z;
    float roof=run_drive.w;
    float spark=run_alarm.z;
    float brake=smoothstep(.0,.29,run_alarm.x); // 失守制动尾光。
    float off=abs(pos.z+53.8);
    float length_mask=1.-smoothstep(10.3,13.,abs(pos.x+2.18));
    float slip=pos.z+53.8+.024*run_alarm.w*max(pos.x-5.,.0);
    float tire=exp(-abs(abs(slip)-4.96)*2.14);
    float behind=smoothstep(6.,10.,pos.x);
    float mark=abs(mod(ground.x+21.,42.)-21.);
    float expansion=1.-smoothstep(.055,.24,mark);
    float studs=smoothstep(.4,.47,abs(fract(ground.y*1.47)-.5));
    float highway=banked_line(pos);
    float boundary=min(abs(highway+61.67),abs(highway+45.46));
    float marker=1.-smoothstep(.065,.124,boundary);
    float strobe=1.-smoothstep(.17,.67,abs(mod(ground.x+3.2,6.4)-3.2));
    float bead=exp(-3.5*boundary)*strobe;
    vec3 guide=mix(vec3(.99,.17,.014),vec3(.066,.55,1.),step(-53.,highway));
    vec3 c=light*(1.-.55*roof);
    c+=expansion*(.042+.104*studs)*vec3(.74,.88,1.);
    c+=guide*(marker*.067+bead*.28);
    c*=1.-.43*tire*behind;
    float streak=.5+.5*cos(ground.x*.58+sin(pos.z*26.)*.59);
    float scatter=.45+streak*.32+wet*.65;
    vec3 rail=mix(vec3(.001,.59,.97),vec3(.097,.155,1.),storm);
    float under=exp(-abs(off-5.49)*1.81);
    c+=mix(rail*.28,vec3(.75,.009,.014),brake)*under*length_mask*scatter;
    float tail=exp(-abs(pos.x-10.1)*.58)*exp(-abs(off-4.93)*1.3);
    c+=vec3(1.,.013,.082)*tail*scatter*(.44+brake*.7);
    c+=guide*.068*streak*under*tire*behind;
    float beam=exp(-abs(off-4.)*.89)*smoothstep(12.,14.,-pos.x);
    c+=vec3(.28,.58,.93)*beam*scatter*.44;
    if(run_emitter.y>.001){
        float water=.44+.26*sin(ground.y*84.1+5.*sin(ground.x*2.19))+.23*sin(ground.y*44.+ground.x*3.1);
        float falloff=exp(-.37*abs(pos.z+62.57));
        float u=pos.x-run_emitter.x+water*.32;
        float dx=min(abs(u+5.06),min(abs(u+.74),abs(u-3.66)));
        float shaft=exp(-dx*(2.62-water))*falloff;
        c+=vec3(.005,.61,.95)*(shaft*.54+.13*exp(-abs(u)*.16)*falloff)*water*run_emitter.y;
    }
    float strip=pow(.5+.5*cos(ground.x*.785398),6.);
    c+=roof*(.042+.27*strip)*vec3(.21,.6,.96)*scatter;
    c+=vec3(.24,.36,.68)*spark*(.2+wet);
    // 主车道是远景的暗部基准，保留反射颜色，限制高光面积。
    float peak=max(c.r,max(c.g,c.b));
    return c*.716/(1.+peak*.84);
}
