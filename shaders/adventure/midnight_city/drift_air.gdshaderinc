// 只在混合镜头的城市深度段运行。主镜头与倒影使用同一米制雾场和灯光。
uniform vec4 drift_state; // 路程、时间、播报、光效。
uniform vec4 drift_key; // 临街主光和空气浓度。
uniform vec4 drift_fill; // 高处楼宇反射的次光。

float drift_hash(vec2 p){
    vec3 f=fract(p.xyx*vec3(.1031,.11369,.13787)); // 无纹理低频噪声。
    f+=dot(f,f.yzx+19.19);
    return fract((f.x+f.y)*f.z);
}

float drift_smoke(vec2 p){
    vec2 base=floor(p); // 云团格点。
    vec2 w=smoothstep(vec2(0.),vec2(1.),fract(p));
    return mix(mix(drift_hash(base),drift_hash(base+vec2(1,0)),w.x),
        mix(drift_hash(base+vec2(0,1)),drift_hash(base+vec2(1,1)),w.x),w.y);
}

// 从邻近实际发光体抽取色彩，压制单一过曝灯管的溢出。
vec3 drift_scatter(sampler2D scene, vec2 uv, vec2 to_texture){
    vec3 c=rad_decode(textureLod(scene,clamp(uv,vec2(.001),vec2(.999))*to_texture,0.).rgb);
    return c/(1.+dot(c,vec3(.48)));
}

vec3 drift_atmosphere(vec3 source, vec2 uv, float d, bool mirror, sampler2D scene){
    float layer=smoothstep(81.,178.,d); // 车台与道路全部位于该范围之前。
    float depth=1.-exp(-max(0.,d-95.)*.00148);
    float range=clamp(d,160.,930.);
    vec2 to_texture = vec2(1., mirror ? 400. / float(textureSize(scene,0).y) : 1.); // 完整镜头到当前纹理的比例。
    uv /= to_texture;
    vec2 screen=vec2(uv.x,mirror?1.-uv.y:uv.y); // 镜像与实景的同向屏幕坐标。
    float t=drift_state.y;
    vec2 p=(screen-vec2(.5,.24))*vec2(1422.,800.)*range/3100.; // 视锥在深度切片上的尺寸。
    p.x-=drift_state.x;
    float bank=drift_smoke(vec2(p.x*.024,p.y*.041+t*.206)); // 近处湿气。
    float cloud=drift_smoke(vec2(p.x*.057-t*.13,p.y*.104+t*.27)); // 远处热气。
    float smoke=.25+.57*bank+.27*cloud; // 湿度的低频场压暗两次灯潮之间的空段。
    float meter=mod(drift_state.x,1800.); // 光色随街区回卷，雨雾相位连续。
    float industry=smoothstep(1392.,1450.,meter)*(1.-smoothstep(1558.,1605.,meter));
    float ribbon=.5+.5*sin(p.x*.049+screen.y*3.1+bank*2.1);
    float blend=clamp(.38+.46*ribbon+.32*(.28-screen.y),.0,1.);
    vec3 hue=mix(drift_key.rgb,drift_fill.rgb,blend);
    float volume=drift_key.a*smoke*layer;
    float heat=pow(max(0.,bank*cloud),1.6);
    // 近处的空气保持透明。让远灯只照亮附近的雾，亮部保留色相和轮廓。
    float pockets=smoothstep(.48,1.,ribbon)*(.34+.66*bank);
    float a=(.014+.25*depth)*volume;
    vec3 dusk=mix(vec3(.009,.044,.154),drift_fill.rgb,.14);
    vec3 fog=(dusk*.7+hue*(.093+1.02*pockets))*a;
    fog+=vec3(1.,.128,.007)*industry*layer*(.024+heat*.36)*(.37+depth);
    float strength=max(max(source.r,source.g),source.b);
    float windows=smoothstep(.075,.71,strength);
    float night=1.-(.12+.38*depth)*layer;
    vec3 value=source*mix(night,1.06,windows)*(1.-min(.60,a*.59));
    value+=fog*(1.-windows*.77);
    vec3 bleed=drift_scatter(scene,uv+vec2(.008,.012),to_texture)+drift_scatter(scene,uv-vec2(.008,.012),to_texture);
    bleed+=drift_scatter(scene,uv+vec2(-.012,.009),to_texture)+drift_scatter(scene,uv+vec2(.012,-.009),to_texture);
    value+=bleed*volume*(.021+.032*pockets);
    // 连续的扇形光束由低处投向湿气，和远方天际线保持各自的视差。
    float altitude=clamp(.62-screen.y,.0,.68);
    float cone=abs(fract((p.x+bank*2.)*.01055556+.22+altitude*(.24+.06*sin(t*.52)))-.5);
    float shaft=exp(-cone/(.009+altitude*.098))*smoothstep(0.,.21,altitude);
    value+=mix(hue,vec3(.42,.71,1.),.4)*shaft*volume*depth*(.046+.175*cloud);
    // 让红热蒸汽在储罐前方卷动，远层烟尘在后方接住检修灯。
    if(industry>.001){
        vec2 gas=vec2((screen.x-.5)*12.-drift_state.x*.114,screen.y*5.+t*.73);
        float vapor=drift_smoke(gas+vec2(1.8*cloud,bank))*.68+drift_smoke(gas*2.4)*.32;
        float plume=smoothstep(.48,.92,vapor)*industry*layer;
        value=mix(value,vec3(.78,.18,.041),plume*.34);
        vec2 spark=vec2(gas.x*2.3,gas.y*2.4+t*2.2);
        float seed=drift_hash(floor(spark));
        float ember=1.-smoothstep(.0,.088,length((fract(spark)-.5)*vec2(1.3,.52)));
        value+=vec3(1.,.31,.04)*ember*step(.84,seed)*industry*layer;
    }
    // 湿热空气里的斜雨只在逆光楼群前出现，路面和战斗层不受影响。
    vec2 rain=vec2((screen.x+screen.y*.103)*132.-t*8.,screen.y*15.-t*6.);
    float phase=drift_hash(floor(rain));
    float thread=1.-smoothstep(.0,.086,abs(fract(rain.x)-.5));
    float drip=thread*smoothstep(.88,.97,phase)*(1.-smoothstep(.12,.5,abs(fract(rain.y)-.5)));
    value+=drip*layer*(.034+bleed*.15)*mix(hue,vec3(1.),.42);
    return max(value,vec3(0.));
}
