// 七段街景的材质。所有灯箱、船只与轨道使用正式场景的混合投影、深度和镜面。
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
#include "res://shaders/adventure/midnight_city/world3d_cinematic_projection.gdshaderinc"
#include "res://shaders/adventure/midnight_city/world3d_radiance_encoding.gdshaderinc"

uniform sampler2D marquees : filter_linear_mipmap, repeat_disable; // 自制灯箱图集。
uniform sampler2D cast_art : filter_linear_mipmap, repeat_disable; // R11 人物与同卡浮饰分层。
uniform sampler2D reunion : filter_linear_mipmap, repeat_disable; // 雨窗影院超宽画幅。
uniform sampler2D broadcast : filter_linear, repeat_disable; // 复用本局唯一新闻源。
#include "res://scripts/adventure/midnight_city/heart/curfew.gdshaderinc"
uniform vec4 orchestra;
uniform vec4 downbeat;
uniform vec4 city_phase; // 雨量、全城联播、红色戒严、换幕亮度。
uniform vec4 drift_fill; // 谷底雾光随远方天光变化。
uniform vec4 guide_tint; // 本区护栏的引导灯颜色。
uniform vec4 drift_state; // 路程、城市秒数、是否直播、是否开启光效。
varying vec3 position_m; // 主镜头和反射镜头间共用的世界位置。
varying flat vec2 tag; // 材质号和发光系数。
varying vec3 tint; // 灯具线性色。

// 给窗户和临街人群提供跨镜头稳定的随机量。
float unit_hash(vec2 p){
    vec3 q = fract(p.xyx * vec3(.1031,.1099,.0973)); // 周期内的散列种子。
    q += dot(q, q.zyx + 31.7);
    return fract((q.x + q.y) * q.z);
}

uniform sampler2D guides : filter_nearest, repeat_disable; // 离线采样的道路中心线。
// 局部车身沿离线铺路时的中心线转动，前后灯、风挡、车顶与接地暗面共享一个坐标系。
vec3 motorway(vec3 local,vec2 seed,int row){
    float length_m=texelFetch(guides,ivec2(0,row),0).w; // 整条曲线米数。
    float flow=sign(seed.y); // 分隔带两侧方向相反。
    float rate=abs(seed.y)>2.?17.:24.;
    float coord=fract((seed.x+flow*rate*drift_state.y)/length_m)*511.;
    int a=min(510,int(coord)); // 相邻横截面。
    vec3 p=texelFetch(guides,ivec2(a,row),0).xyz;
    vec3 q=texelFetch(guides,ivec2(a+1,row),0).xyz;
    vec3 axis=normalize(q-p);
    vec3 lateral=normalize(vec3(-axis.z,0.,axis.x));
    vec3 up=cross(lateral,axis);
    return mix(p,q,fract(coord)) + lateral*(seed.y+local.z) + up*local.y + axis*(local.x*flow);
}

void vertex(){
    tag = UV2;
    tint = pow(COLOR.rgb, vec3(2.15));
    int packed_id = int(UV2.x+.5)-200;
    int model = packed_id%80;
    vec3 local = VERTEX; // 车的顶点以底盘中心为原点，其余模型已使用地块坐标。
    if(packed_id>=0 && (model==68 || model==69)){
        local=motorway(VERTEX,UV,(packed_id/80)*2+model-68);
    }
    if(abs(UV2.x-71.)<.25){
        // 金融塔的秒针顶到止挡后回跳，关闭可选动效时停在原位。
        vec2 pivot=vec2(-675.,19.4);
        float phase=fract(drift_state.y);
        float swing=smoothstep(.0,.1,phase)*(1.-smoothstep(.48,.86,phase));
        float angle=-.37-.125*swing*drift_state.w;
        // 第二幕金融塔秒针倒转。同一块金融钟的玻璃、刻度和反射仍走原有几何。
        angle+=city_phase.y*drift_state.w*(.084*orchestra.x+city_phase.z*(drift_state.y*.69+.28*orchestra.w));
        local.xy=pivot+mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle)))*(local.xy-pivot);
    }
    position_m = (MODEL_MATRIX * vec4(local, 1.0)).xyz;
    vec4 clip = cinematic_position(position_m, VIEW_MATRIX, PROJECTION_MATRIX, CAMERA_POSITION_WORLD);
    if(position_m.z < -78. && (main_lens(CAMERA_POSITION_WORLD) || reflected_lens(CAMERA_POSITION_WORLD))){
        // 立交远端与旧城区同一视线下共享深度。仅分配城市的深度区间，
        // 不改 XY 或齐次 W，保留透视、曲面纹理和道路前景的真实遮挡。
        float remap = clip.w*.00438+.334;
        clip.z = -PROJECTION_MATRIX[2].z*clip.w + PROJECTION_MATRIX[3].z*remap;
    }
    POSITION = clip;
}

// 用连续波面替代随帧跳变的高频噪点。
float chop(vec2 p){
    vec2 cell=floor(p);
    vec2 f=smoothstep(vec2(0.),vec2(1.),fract(p)); // 波面插值。
    return mix(mix(unit_hash(cell),unit_hash(cell+vec2(1,0)),f.x),
        mix(unit_hash(cell+vec2(0,1)),unit_hash(cell+vec2(1,1)),f.x),f.y);
}

// 海湾的纵向灯影跟随桥墩、落日和两侧酒店，风浪仅扰动水面采样。
vec3 bay(vec2 p, float time){
    vec2 q = vec2(p.x + 380., -p.y - 74.); // 码头坐标。
    float wind = chop(q * vec2(.27,.65)+vec2(time*.47,.35*time)); // 近风与折射。
    float wave = sin(q.y * 1.71 + 6.4*wind + time * 1.7);
    float glint = chop(q * vec2(.88,1.37) + vec2(time*.71,wind*2.7-time*.3)); // 碎波粗糙度。
    float x = q.x + wave * 1.08 + (glint - .5) * 4.5;
    float strip = abs(fract((x + 2.) * .2) - .5);
    vec3 base = mix(vec3(.001,.029,.081),vec3(.009,.003,.045),smoothstep(1.,70.,q.y)); // 深水底色。
    vec3 pink = vec3(1.,.055,.135); // 夕阳的暖色尾迹。
    vec3 blue = vec3(.015,.59,1.); // 码头轮廓灯。
    vec3 sheen = mix(pink, blue, smoothstep(0.,.34,strip)) * .19;
    sheen += pink * 1.25 * exp(-abs(x)*.16) + blue * exp(-abs(abs(x)-33.)*.67);
    sheen += vec3(.98,.13,.075) * exp(-abs(abs(x)-49.)*.18);
    float spark=smoothstep(.42,.95,.65*glint+.22*wave+.20*wind); // 迎光波峰。
    return base*(.86+wave*.18) + sheen*(.042+2.9*spark*spark*spark+.062*wave);
}

// 窗格含隔板、天花灯、室内背光和投向路面的窗下阴影。
vec3 rooms(vec2 uv, vec3 emission){
    vec2 cell = floor(uv);
    vec2 f = fract(uv); // 单窗相对位置。
    float occ = unit_hash(cell + floor(position_m.z));
    float unit=unit_hash(floor(cell*vec2(.25,.50))); // 一套客房或半层办公室共用灯闸。
    float lit=smoothstep(.47,.74,occ*.63+unit*.37);
    float pane = step(.048,f.x) * step(.09,f.y) * step(f.y,.92); // 窗框。
    vec3 spill = mix(emission,vec3(1.,.53,.23)*tag.y,step(.80,occ));
    float ceiling = exp(-abs(f.y-.21)*24.);
    float blind = 1.-step(.48,occ)*step(f.y,occ*.53)*.72;
    return spill*(.033+pane*lit*blind*(.55+ceiling*.94-.34*f.y)) + vec3(.003,.005,.018);
}

// 以近侧入口平面划分地块，在统一城市镜头下也保留深处几百米的透视视差。
bool outside_drop(int block, vec3 point){
    vec4 lens=urban_lens(); // 光心。
    float entrance=point.x*(lens.y+94.)/max(1.,lens.y-point.z)-mod(drift_state.x,1800.);
    vec2 bounds=block==0?vec2(-156.,92.):block==1?vec2(-608.,-508.):block==2?vec2(-946.,-742.):vec2(238.,548.);
    float dist=mod(entrance-bounds.x+900.,1800.)-900.;
    return dist<0. || dist>bounds.y-bounds.x;
}

// 楼板、镀膜窗、幕墙压条和顶灯的共同节距。反射带沿弧面连续游动。
vec3 glazing(vec2 coord,vec3 hue,vec3 pos){
    vec2 cell=floor(coord); // 楼层与窗序。
    vec2 f=fract(coord); // 单窗内位置。
    float slot=unit_hash(cell+floor(pos.z*.08));
    float hall=unit_hash(vec2(floor(coord.x*.20),cell.y)); // 相邻几扇窗共享亮度。
    float coverage=step(.065,f.x)*step(.14,f.y)*step(f.y,.96);
    vec3 normal=normalize(cross(dFdx(pos),dFdy(pos))); // 视角随面的方向变化。
    float phase=atan(pos.x,-pos.z-45.)+atan(normal.x,abs(normal.z)+.01)*1.61;
    float refl=.5+.5*sin(phase*7.+pos.y*.022);
    float spec=pow(max(refl,0.),9.);
    vec3 sky=mix(vec3(.003,.006,.022),vec3(.028,.119,.249),spec);
    vec3 glass=sky*(.23+.77*refl)+hue*.021;
    float power=smoothstep(.70,.79,.50*slot+.50*hall); // 避免一整面幕墙均匀点亮。
    float amber=step(.918,slot)*step(.84,hall);
    vec3 lamp=mix(hue*.74,vec3(.93,.43,.14),step(.768,hall));
    lamp=mix(lamp,vec3(2.15,1.23,.52),amber); // 极少数留到天亮的暖窗。
    float partition=step(.075,fract((f.x+.03)*2.));
    float penumbra=1.-smoothstep(.32,.95,f.y)*.56;
    vec3 suite=lamp*(.26+slot*.57)*power*(penumbra+.7*exp(-abs(f.y-.24)*18.))*partition;
    float sill=step(.975,f.y)*(.028+.16*spec);
    float group=1.-step(.90,fract(coord.y/11.))*.77;
    return vec3(.0018,.004,.014)+coverage*group*(glass+suite)+sill*hue;
}

// 把行车曲线用世界米制里程展开，每辆车的头尾灯、投光和壳体沿同一车道转动。
vec3 carriageway(vec2 lane,vec3 lamps){
    float curb=abs(fract(lane.y)-.5);
    float divider=1.-smoothstep(.011,.037,.5-curb);
    float dash=step(.61,fract(lane.x*.1428));
    float spill=pow(max(0.,.5+.5*cos(lane.x*.524)),8.);
    return vec3(.023,.035,.068)*(1.1+.37*spill)+lamps*(.04+.15*spill)+divider*dash*.61;
}

vec3 movers(vec2 lane,float sec,float direction){
    float line=floor(lane.y); // 左右车道速度分开。
    float period=27.2+line*11.13+direction*3.8;
    float advance=lane.x-direction*sec*(15.5+line*5.32)+line*13.7; // 弧长一致的流速。
    float x=(mod(advance+.5*period,period)-.5*period)*direction;
    float y=abs(fract(lane.y)-.5); // 到车道中心的横向距离。
    float seed=unit_hash(vec2(floor((advance+.5*period)/period),line));
    float tail=1.8+seed*1.45;
    if(y>.405 || x < -tail-2.6 || x>4.2 || seed<.22){discard;}
    float glass=step(.78,abs(x));
    vec3 white=vec3(.42,.79,1.); // 前灯。
    vec3 red=vec3(1.,.019,.007); // 尾灯。
    vec3 glow=white*exp(-abs(x-1.89)*.62)*.65+red*exp(-abs(x+tail)*.56)*.91;
    float lamp=exp(-abs(y-.19)*17.);
    vec3 core=white*exp(-abs(x-1.94)*3.6)+red*exp(-abs(x+tail)*3.);
    vec3 paint=mix(vec3(.02,.027,.046),vec3(.38,.54,.72),seed*seed)*(1.-.74*glass);
    float body=step(-tail,x)*step(x,1.94)*step(y,.274);
    return paint*body+vec3(.034,.049,.075)*(1.-body)+glow*(.45+lamp)+core*(1.05+4.*lamp);
}

// 电梯井上部保留玻璃高光，向下逐渐隐入冷雾，底层道路仍有成组亮点。
vec3 altitude(vec3 v,vec3 point){
    float fall=smoothstep(0.,335.,-point.y); // 越过匝道下缘，楼身渐次消失。
    float far=smoothstep(114.,722.,-point.z);
    float x=point.x-drift_state.x; // 所有投光都固定在建筑的位置。
    float core=.5+.5*cos((x+point.y*.19)*.03839724-1.7+point.z*.013); // 每圈十一组灯区。
    float bounce=smoothstep(.4,1.,core)*exp(-abs(point.y+109.)*.009);
    vec3 sky=mix(vec3(.006,.022,.10),vec3(.024,.17,.42),bounce);
    sky+=drift_fill.rgb*(.037+.073*bounce);
    vec3 well=mix(sky,vec3(.002,.005,.022),smoothstep(.32,.99,fall));
    float transmission=(1.-.82*far)*exp(-1.65*fall);
    return v*transmission+well*(.163*fall+.84*far);
}

void fragment(){
    if(reflected_lens(CAMERA_POSITION_WORLD) && position_m.y < .012){discard;}
    float t = drift_state.y * drift_state.w; // 可选光效关闭后时变灯效静止。
    vec2 p = vec2(position_m.x - drift_state.x,position_m.z); // 静止街区坐标。
    int id = int(tag.x + .5); // 对齐离线生成的面类型。
    bool deep=id>=200;
    if(deep){
        int borough=(id-200)/80;
        if(outside_drop(borough,position_m)){discard;}
        id-=200+borough*80;
        if(id==68 || id==69){id=0;}
    }
    vec3 light = tint * tag.y; // 线性光能。
    if(id==71){
        light*=.81+.19*abs(2.*UV.y-1.);
    }else if(id==70){
        vec3 n=normalize(cross(dFdx(position_m),dFdy(position_m))); // 倒角面反射灯具。
        vec3 ray=normalize(position_m-CAMERA_POSITION_WORLD);
        vec3 r=reflect(ray,n); // 近景抛光金属用狭长高光，避免整块曝光遮挡战场。
        float line=pow(max(0.,cos(6.*r.x+1.8*r.z+.16*position_m.y)),13.);
        float rim=pow(clamp(1.-abs(dot(n,ray)),0.,1.),2.);
        float grain=.92+.075*sin(UV.y*147.+UV.x*3.);
        light=light*(.123+.41*line+.34*rim)*grain;
        light+=(guide_tint.rgb*.10+vec3(.04,.066,.095))*(rim+line*.81);
    }else if(id >= 20){
        bool live = id >= 90;
        int key = live ? id-90 : id-20;
        vec2 tile = vec2(float(key%8),float(key/8)); // 8 × 6 的图集。
        vec2 uv = (tile + clamp(UV,.005,.995))/vec2(8.,6.);
        vec3 art = texture(marquees,uv).rgb;
        if(key==32){
            // 车窗玻璃前的雨线独立滑落，字标和人脸保持原画构图。
            art=texture(reunion,UV).rgb;
            vec2 trail=vec2(UV.x*119.,UV.y*2.9);
            float rain=unit_hash(vec2(floor(trail.x),24.));
            float wet=smoothstep(.42,.54,UV.x)*(1.-smoothstep(.62,.78,UV.x));
            float droplet=length(vec2((fract(trail.x)-.5)*4.,fract(trail.y-t*(.24+rain)+rain*13.)-.5));
            art+=vec3(.43,.88,1.)*wet*(1.-smoothstep(.0,.28,droplet))*step(.68,rain)*drift_state.w;
        }
        if(key>=36 && key<=43){
            // 对位到每张卡的眼睛。横向移动量只作用在人物和浮饰，题字不动。
            vec2 eye=key==36 ? vec2(.46,.255) : key==37 ? vec2(.51,.312) :
                     key==38 ? vec2(.54,.289) : key==39 ? vec2(.56,.283) :
                     key==40 ? vec2(.59,.287) : key==41 ? vec2(.344,.258) :
                     key==42 ? vec2(.68,.410) : vec2(.444,.227);
            float slide=sin(t*.82+float(key))*.024;
            float slot=float(key-36);
            vec2 crop=eye+(UV-vec2(.725+slide,.400))*vec2(1.72,.286);
            float fade=smoothstep(0.,.065,crop.x)*(1.-smoothstep(.936,1.,crop.x))*smoothstep(.435,.515,UV.x);
            vec4 face=texture(cast_art,vec2((slot+clamp(crop.x,.004,.996))*.125,clamp(crop.y,.004,.996)*.75));
            art=mix(art,face.rgb,fade*face.a);
            vec2 accent=clamp(vec2(UV.x+.026-slide*2.,.21+UV.y*.69),vec2(.012),vec2(.988));
            vec4 foil=texture(cast_art,vec2((slot+accent.x)*.125,.75+accent.y*.25));
            art=mix(art,foil.rgb,foil.a*smoothstep(.36,.54,UV.x));
        }
        if(key==4 || key==45){
            // 录音的波形像素由声纹条码生成，给飞艇留下呼吸的下缘。
            float x=floor(UV.x*86.);
            float voice=unit_hash(vec2(x,45.))*(.55+.45*sin(x*.42-t*4.8));
            float wave=abs(UV.y-.9);
            float meter=(1.-smoothstep(.006,.015,wave-voice*.067))*step(.32,fract(UV.x*86.));
            art+=vec3(.06,.88,1.)*meter*(key==4 ? 1. : .46*smoothstep(.58,.7,UV.x))*drift_state.w;
        }
        if(key==44 || key==45 || key==47){
            // 旋转的柔光箱只擦过产品的高亮切面。
            float stripe=abs(UV.x+UV.y*.19-.84-.24*sin(1.82*t));
            float hit=exp(-stripe*31.)*smoothstep(.55,.67,UV.x)*smoothstep(.18,.93,max(art.r,art.b));
            art+=vec3(.39,.45,.5)*hit*drift_state.w;
        }
        if((live || city_phase.y>.5) && drift_state.z > .5){
            // 接力播报使用真实镜头，播报发生前仍显示商业广告。
            vec2 shot=vec2(UV.x,(UV.y-.40)*.70+.5);
            if(city_phase.y>.5){
                // 使用屏幕自身的导数估计长宽比，竖屏保留画面中心，横幅整帧连播。
                float aspect=clamp(length(dFdy(UV))/max(length(dFdx(UV)),.00001),.25,8.);
                float ratio=aspect*.45;
                shot.x=.5+(UV.x-.5)*min(1.,ratio);
                shot.y=.5+(UV.y-.40)*1.22/max(1.,min(ratio,2.1));
            }
            art = texture(broadcast,shot).rgb;
            if(city_phase.y>.5){
                float stripe=abs(fract(shot.y*.84+t*.34+float(key)*.113)-.5);
                float sweep_light=exp(-stripe*67.)*(.28+.61*orchestra.z);
                float luma=dot(art,vec3(.21,.66,.13));
                art=mix(art,vec3(luma)*vec3(1.07,.98,.91),.18+.21*city_phase.z);
                art*=.84+.13*orchestra.x;
                art+=downbeat.rgb*(.032+.091*downbeat.a)*sweep_light;
            }
            if(UV.y>.80){ // 留住原始画面下方的新闻识别带。
                vec2 gfx=vec2(UV.x*3.08,(UV.y-.80)*5.);
                art=gfx.x<1. ? texture(marquees,(vec2(2.,4.)+gfx)/vec2(8.,6.)).rgb : vec3(.027,.049,.126);
                if(gfx.x>1.08 && gfx.y<.42){art=vec3(.85,.035,.11);}
            }
        }
        float refresh=.98+.025*sin(t*1.7+float(key)); // 氙灯电流的轻微变化。
        float sweep=smoothstep(.935,1.,cos(6.283*UV.x-t*.86+UV.y*.8))*drift_state.w;
        float focus=1.-.29*smoothstep(.37,.5,abs(UV.x-.5)); // 弧端朝侧墙退光。
        vec2 joint=abs(fract(UV*vec2(10.,4.))-.5);
        float seam=.058*smoothstep(.479,.5,max(joint.x,joint.y)); // 玻璃模块的微小接缝。
        light=pow(max(art,vec3(0.)),vec3(2.18))*tag.y*(refresh+.085*sweep-seam)*focus;
        light+=tint*(.002+.006*sweep);
    }else if(id==12){
        light=glazing(UV,light,position_m);
    }else if(id==13){
        light=carriageway(UV,light);
    }else if(id==14 || id==15){
        light=movers(UV,t,id==14?1.:-1.)*tag.y;
    }else if(id==16){
        light*=.33+.7*step(.04,fract(UV.y*1.5));
    }else if(id==17){
        light*=.39+.52*step(.074,fract(UV.x*.77))+.23*step(.1,fract(UV.y*8.));
    }else if(id==18){
        light=rooms(UV,light*.48);
    }else if(id==19){
        vec2 crossroad=abs(fract(UV)-.5);
        light*=.035+.9*step(.463,max(crossroad.x,crossroad.y))*unit_hash(floor(UV*11.));
    }else if(id==1){
        light = rooms(UV,light);
    }else if(id==2 || id==3){
        float edge = abs(UV.y-.5); // 灯管按投影像素收窄高亮核心。
        light *= .73+.62*(1.-smoothstep(.05,.5,edge));
        if(id==3){light*=.36+1.1*smoothstep(.12,.68,sin(p.x*1.8-t*5.2));}
    }else if(id==4){
        light = bay(vec2(position_m.x-mod(drift_state.x,1800.),p.y),t);
    }else if(id==5){
        vec2 sun = (UV-.5)*2.; // 海湾的巨型条纹太阳灯幕。
        if(dot(sun,sun)>.975 || (UV.y>.49 && fract(UV.y*16.) < (UV.y-.46)*.96)){discard;}
        light = mix(vec3(2.,1.25,.23),vec3(1.45,.014,.26),smoothstep(.04,.92,UV.y));
    }else if(id==6){
        light *= .69 + .5*UV.y;
        light += vec3(.015,.028,.046)*smoothstep(.71,1.,UV.x);
    }else if(id==7){
        light *= vec3(.32,.55,.78)+vec3(.49,.25,.14)*(1.-UV.y);
        light += vec3(.82,.26,.16)*exp(-UV.y*18.);
    }else if(id==8){
        vec2 body = UV-.5; // 逆光剪影，头、肩、躯干、双腿分别保留间隙。
        float head = length((body-vec2(0.,-.404))*vec2(1.84,1.));
        float torso = length((body-vec2(0.,-.089))*vec2(1.12,.84));
        float legs = abs(abs(body.x)-.116);
        if(head>.098 && torso>.25 && (body.y<.09 || legs>.083)){discard;}
        light += vec3(.012,.010,.022);
    }else if(id==10){
        float pool=.10+.64*pow(.5+.5*cos(p.x*1.570796+.52),3.);
        light = (guide_tint.rgb+vec3(.034,.033,.056)) * pool*tag.y;
    }else if(id==11){
        vec2 q=UV*2.-1.; // 热交换器的转子和防护环。
        float r=length(q);
        if(r>1.){discard;}
        float rotor=fract(atan(q.y,q.x)*1.90986-t*.69+r*.47);
        float core=smoothstep(.09,.21,r)*(1.-smoothstep(.75,.78,r));
        float blade=(1.-smoothstep(.39,.47,rotor))*core;
        float grill=step(.065,fract(r*9.));
        light=vec3(.027,.008,.006)+vec3(1.,.095,.008)*(.22*core+blade*.81)*grill;
        light+=vec3(1.,.33,.031)*(exp(-abs(r-.86)*68.)*2.+exp(-abs(r-.12)*83.));
    }else if(id==9){
        float rib = abs(fract(position_m.y*.66)-.5);
        light *= (.54+.4*UV.x)*(1.-.6*smoothstep(.41,.495,rib));
        light += vec3(.32,.036,.006)*exp(-UV.y*6.);
    }else{
        float top = .4+.44*(1.-UV.y);
        light *= top;
        light += vec3(.005,.008,.019)*(1.-UV.y);
    }
    // 护栏和对向车道收成一笔连续的暗线，广告与远处的大跨度高架不受影响。
    if((position_m.z> -64. && position_m.z< -62.5 && position_m.y<1.39) ||
       (position_m.z> -76. && position_m.z< -68.5 && position_m.y< -3.96 && position_m.y> -5.1)){
        light*=.31/(1.+.76*max(light.x,max(light.y,light.z)));
    }
    if(deep){light=altitude(light,position_m);}
    light=district_response(light,position_m);
    // 每层雾沿城市绝对坐标缓慢平流，保留屏幕发光核心和近处实物的黑位。
    if(city_phase.x>.001 && position_m.z < -66.){
        float depth=max(0.,-position_m.z-66.);
        float wind=position_m.x-drift_state.x+drift_state.y*3.3;
        float bank=.73+.15*sin(wind*.083-position_m.z*.024)+.12*sin(position_m.y*.23+wind*.039);
        float density=(1.-exp(-depth*.019))*bank*city_phase.x;
        float low=1.-smoothstep(-55.,26.,position_m.y);
        vec3 haze=mix(vec3(.048,.092,.16),vec3(.081,.132,.184),low)+drift_fill.rgb*.15;
        if(city_phase.y>.5){
            float cloud=.5+.5*sin(position_m.y*.19+wind*.052+sin(position_m.z*.09+wind*.026)*2.1);
            float beam=exp(-abs(position_m.y+7.+sin(wind*.063)*9.)*.099);
            vec3 blue=vec3(.026,.054,.105)*(.58+cloud*.54);
            vec3 red=vec3(.076,.006,.012)*(.31+.69*cloud)*beam*(.53+orchestra.x);
            haze=mix(blue+drift_fill.rgb*.054+downbeat.a*downbeat.rgb*.032,blue*.32+red,city_phase.z);
            density*=.91+.27*beam;
        }
        light=mix(light,haze+light*.13,min(.96,density*(id>=20?.50:1.)));
    }
    ALBEDO = rad_encode(light);
}
