// 不日城车组共用信号。以实际前进米数驱动轮下接缝，雨只接收原生天气样本。
uniform vec4 run_drive; // 米数、秒、降雨和隧道遮蔽。
uniform vec4 run_alarm; // 失守进度、失守行、天空放电和弯道侧倾。
uniform vec4 run_lanes; // 四路独立的登乘脉冲。
uniform bool run_enabled=false;
uniform vec2 run_emitter; // 横向投影光心与强度。

// [param x] 是车体沿道路的坐标。返回前轴跨过伸缩缝后的阻尼响应。
float expansion_joint(float x){
    float d=mod(run_drive.x-x+21.0,42.0); // 距离上一次轮胎接触缝的路程。
    return sin(d*1.08)*exp(-d*.244);
}

// [param p] 为当前车局部点，[param tag] 是模型中的表面编号。
float tread_lift(vec3 p,float tag){
    float lane=clamp(floor((p.z+4.9)/2.45),0.,3.); // 脚点对应的轨道。
    float load=run_lanes[int(lane)];
    return (tag>5.5 && tag<6.5) ? (.017+.127*load)*(.5+.5*cos(7.*p.x-run_drive.y*18.)) : 0.;
}

// 倒角以舱壁距离衡量，底部进水槽接住广告反光。暗格的中央放原生脚点与角色投影。
vec3 nursery(vec2 p,vec2 grid,vec3 lit,float power){
    vec2 i=floor(grid);
    vec2 q=(fract(grid)-.5)*vec2(1.85,2.45);
    vec2 a=abs(q);
    vec2 v=a-vec2(.763,1.063);
    float rim=.162-(length(max(v,vec2(0.)))+min(max(v.x,v.y),0.));
    float aa=clamp(fwidth(rim),.01,.05);
    float seam=smoothstep(.008,.044+aa,rim);
    float bevel=exp(-abs(rim-.064)*34.);
    float gasket=exp(-abs(rim-.117)*37.);
    float shift=city_hash(i);
    float wet=smoothstep(.015,.6,run_drive.z);
    float route=run_drive.x;
    float night=run_alarm.x;
    float gate=1.-smoothstep(.025,.54,night+i.x*.012-abs(i.y-run_alarm.y)*.022);
    float ambient=gate*power;
    vec3 ink=vec3(.003,.005,.008);
    float front=smoothstep(-.48,.81,q.y*.85-q.x*.44);
    float arc=.5+.5*sin(p.x*.68+p.y*.273+route*.129);
    float wave=.5+.5*sin(p.x*.71-p.y*.24+route*.077);
    float polish=.5+.5*sin(p.y*104.+sin(p.x*.4)*.44);
    vec3 nickel=vec3(.064,.089,.105)*(.22+.46*front+.38*wave);
    vec3 pan=vec3(.009,.027,.031)+min(lit,vec3(.134))*.39;
    pan*=.72+.16*shift+.11*step(.5,fract((i.x+i.y)*.5))+.035*polish;
    // 烟色玻璃下的蓄水带和斜切的凹槽。同一块板上有连续反射，不逐格描光圈。
    float pool=1.-smoothstep(.014,.053,abs(a.x-.741));
    float channel=pool*(1.-smoothstep(.68,.94,a.y));
    float flow=.37+.63*pow(.5+.5*sin(11.*q.y-2.2*run_drive.y+shift*27.),2.);
    vec3 side=mix(vec3(.013,.115,.107),vec3(.04,.102,.18),wet);
    pan=mix(pan,ink+side*(.27+.69*flow)*ambient,channel*.78);
    float streak=pow(arc,14.)*(.16+.84*wave);
    vec3 sky=mix(vec3(.24,.72,.86),vec3(.54,.322,.73),wave*wave);
    float rails=.5+.5*sin(87.*q.x+.72*sin(5.*q.y));
    float etched=smoothstep(.294,.642,a.x)*smoothstep(.4,.75,a.y);
    pan*=1.-etched*(.115+.23*rails);
    float gasket_cut=(1.-smoothstep(.025,.052,abs(a.x+a.y-1.77)))*smoothstep(.51,.68,a.x);
    pan+=nickel*gasket_cut*.32;
    pan+=sky*(.003+.019*wet)*streak;
    pan=mix(pan,ink,.29*(1.-smoothstep(.08,.236,rim)));
    pan=mix(ink,pan,seam);
    pan+=bevel*nickel*(.48+.52*front);
    pan*=1.-.78*gasket;
    // 只有一对小金属卡扣露出，留出种植中心。
    float tab=(1.-smoothstep(.015,.055,abs(a.x-.58)))*(1.-smoothstep(.021,.052,abs(q.y-1.134)));
    float sill=(1.-smoothstep(.019,.057,abs(q.y+1.099)))*(1.-smoothstep(.12,.161,a.x));
    pan+=tab*vec3(.065,.072,.068)*(.7+.5*arc);
    pan+=sill*mix(vec3(.069,.205,.193),vec3(.5,.012,.008),smoothstep(-.01,.08,night))*ambient;
    float cell=step(0.,min(grid.x,grid.y))*step(max(grid.x*.1,grid.y*.25),1.);
    float row=1.-smoothstep(.17,.62,abs(i.y-run_alarm.y));
    pan+=row*vec3(.22,.004,.0)*exp(-abs(i.x-night*32.+2.)*1.12)*step(.0,night);
    return mix(ink+nickel*.21,pan,cell);
}

// [param pos] 车体局部坐标。UV 的负数域区分风挡、门槛、接驳舌板和前后仪表。
vec3 run_material(vec3 pos,vec3 normal,vec3 dir,vec3 paint,vec3 rad,vec2 uv,
                  float tire,bool soil,vec2 grid,float power){
    float tag=-uv.y;
    float time=run_drive.y;
    float rain=run_drive.z;
    float blind=run_drive.w;
    float breach=run_alarm.x;
    float lane=clamp(floor((pos.z+4.9)/2.45),0.,3.);
    float load=run_lanes[int(lane)];
    float alarm=smoothstep(-.01,.06,breach);
    float x=pos.x;
    float z=pos.z;
    vec3 blue=mix(vec3(.021,.89,1.),vec3(.244,.22,1.),rain);
    vec3 alert=vec3(1.,.019,.042);
    float speedline=.5+.5*cos(run_drive.x*.51-x*.48+z*.39);
    vec3 glint=mix(blue,vec3(.97,.098,.36),speedline);
    if(soil){
        rad=nursery(pos.xz,grid,rad,power);
    }else if(tag>2.5){
        float t=fract((z+4.9)/2.45)-.5; // 每条轨道的中心。
        float edge=abs(t);
        float steps=.5+.5*cos(6.283*(x*3.03+time*2.5));
        float shade=step(.86,steps);
        float strip=step(.335,edge)*step(edge,.39);
        float stencil=step(.46,fract(x*3.+t*3.6));
        float seam=1.-smoothstep(.013,.029,abs(fract(x*4.)-.5));
        rad=rad*.65+vec3(.021,.028,.052)*(.22+.78*speedline);
        if(tag>5.5 && tag<6.5){rad+=vec3(.092,.098,.12)*shade;}
        rad*=(1.-.74*seam);
        rad+=strip*(vec3(.187,.073,.009)*stencil+load*alert*.43);
        float wave=.5+.5*sin(7.*x+time*5.8+lane*.52);
        if(tag>6.5 || (tag>4.5 && tag<5.5)){
            float chevron=abs(fract(x*1.5-abs(t)*.97)-.48);
            float lit=(1.-smoothstep(.036,.084,chevron))*(1.-smoothstep(.15,.224,edge));
            rad+=lit*mix(vec3(1.,.317,.034),alert,load)*(.018+wave*.058+load*.61);
            rad+=load*alert*.084;
        }else if(tag<4.5){
            float grate=1.-smoothstep(.018,.034,abs(fract(t*8.)-.5));
            rad+=.058*grate;
            float window=(1.-smoothstep(.088,.126,abs(t)))*(1.-smoothstep(.065,.11,abs(abs(x)-9.95)));
            rad+=window*(tag<3.5?mix(vec3(.98,.53,.09),alert,load):mix(blue,alert,alarm))*(.64+load)*max(power,.36);
        }
    }else if(tire>.5){
        float r=length(pos.xy-vec2(uv.x+1000.,uv.y));
        float ring=1.-smoothstep(.012,.045,abs(r-.396));
        rad+=blue*power*(.063+.13*speedline)*ring+vec3(.023,.034,.05)*step(r,.47);
    }else{
        if(tag>1.5){
            float reflection=.5+.5*sin(z*2.+x*.38+run_drive.x*.328);
            rad=mix(vec3(.002,.014,.042),vec3(.03,.159,.232),reflection*.72);
            rad+=glint*(.077*pow(reflection,7.)+.096*smoothstep(.65,1.,normal.y));
            rad+=.14*blue*power*exp(-abs(x+11.89)*27.);
        }else{
            rad+=paint*(.073+.039*speedline)*(1.-alarm*.83);
            rad+=pow(speedline,8.)*glint*.065*max(normal.y,.0);
        }
    }
    // 珍珠漆压低白点，发光件用短刻线提示位置，皇冠灯收敛至车窗底下。
    if(!soil){
        float bright=max(rad.r,max(rad.g,rad.b));
        float pearl=smoothstep(.38,.77,min(paint.r,min(paint.g,paint.b)));
        float led=smoothstep(.05,.56,uv.x);
        float cab=1.-smoothstep(-10.41,-9.94,x);
        if(tag<2.5 && tire<.5){
            vec3 satin=mix(vec3(.37,.46,.52),vec3(.19,.245,.33),cab);
            rad*=mix(vec3(.76),satin,pearl*(1.-led));
            rad*=1.-.49*led;
            rad/=1.+bright*(.58+led*.54);
        }
        if(tag>1.5 && tag<2.5){
            rad*=vec3(.48,.61,.69);
            rad+=pow(speedline,11.)*vec3(.018,.046,.061);
        }
        if(tag>2.5){rad*=mix(.46,.80,load);}
        float peak=max(rad.r,max(rad.g,rad.b));
        rad*=mix(.84,.67,step(.4,uv.x))/(1.+peak*.52);
    }
    // 投影亮带从右到左掠过玻璃与后排水槽。窄幅分色受金属法线限制。
    float sweep=exp(-abs(x-.8-run_emitter.x+1.2)*.35)*run_emitter.y;
    rad+=vec3(.006,.19,.292)*sweep*max(.0,normal.y)*exp(-abs(z+4.21)*.41)*(soil?.16:.73);
    float portal=.5+.5*cos((run_drive.x-x)*.78539816);
    rad*=mix(1.,.62+.55*pow(portal,4.),blind);
    rad+=blind*vec3(.13,.48,.88)*pow(portal,8.)*(soil?.017:.107)*max(.0,normal.y);
    rad+=vec3(.42,.64,1.)*run_alarm.z*(soil?.12:.47)*(.24+.76*normal.y);
    return rad;
}
