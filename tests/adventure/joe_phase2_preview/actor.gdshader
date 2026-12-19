shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/adventure/wonderland/john_furnace_visual.gdshaderinc"
#include "res://shaders/adventure/wonderland/furnace_skill_lights.gdshaderinc"
// 共用真实盘面颜色缓冲；普通身体与铁器只使用两份材质。
uniform sampler2D disk : filter_linear, repeat_disable;
uniform float clock = 0.0;
uniform float event_age = -9.0;
uniform float flash = 0.0;
uniform float failure = 0.0;
uniform float density = 1.0;
uniform float metal = 0.0;
uniform float bend = 1.0;
varying vec4 body_tint;
varying vec2 world_uv;
varying vec2 down_local;
varying float flux;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
// 仅读取当前裁片内的邻域alpha；原生Atlas代理换底图时REGION_RECT由同次绘制自动更新。
// sheet是既有底图，uv是邻域坐标，region是引擎归一化裁片矩形，texel是底图单像素尺寸。
vec4 part_sample(sampler2D sheet,vec2 uv,vec4 region,vec2 texel){
    vec2 lower=min(region.xy,region.xy+region.zw); // 同时兼容镜像源矩形。
    vec2 upper=max(region.xy,region.xy+region.zw); // 当前裁片的最大采样边界。
    vec2 inset=min(texel*.5,(upper-lower)*.5); // 半像素内收，线性滤波不读取相邻分件。
    float inside=step(lower.x,uv.x)*step(lower.y,uv.y)*step(uv.x,upper.x)*step(uv.y,upper.y); // 裁片外按透明轮廓处理。
    vec4 pixel=texture(sheet,clamp(uv,lower+inset,upper-inset)); // 浅浮雕和轮廓共用当前图集裁片，禁止跨图块读色。
    pixel.a*=inside;
    return pixel;
}
// 保留原底光轮廓查询；sheet/uv/region/texel与part_sample含义相同。
float part_alpha(sampler2D sheet,vec2 uv,vec4 region,vec2 texel){return part_sample(sheet,uv,region,texel).a;}
#include "res://tests/adventure/joe_phase2_preview/emergency_light.gdshaderinc"
void vertex(){
    body_tint=COLOR;
    vec2 world=(MODEL_MATRIX*vec4(VERTEX,0.0,1.0)).xy;
    world_uv=(world+vec2(200.0,0.0))/vec2(1500.0,750.0);
    mat2 basis=mat2(MODEL_MATRIX[0].xy,MODEL_MATRIX[1].xy);
    down_local=normalize(inverse(basis)*vec2(0.0,1.0));
    vec3 d=texture(disk,clamp(world_uv,0.0,1.0)).rgb;
    float along=dot(world_uv-vec2(.58,.43),vec2(.454,.891));
    float phase=along-event_age*.62;
    flux=clamp(d.r*.50+exp(-.5*pow(phase/.19,2.0))*exp(-.5*pow((event_age+.19)/.58,2.0))*(.32+flash*.8),0.0,1.6);
    // 连续世界形变场，所有裁片同向；不移动脚点、碰撞体或实际角色节点。
    float gust=exp(-.5*pow((event_age-.10)/.60,2.0))*bend;
    vec2 displacement=vec2(.89,-.454)*(sin(world.y*.047+clock*7.4)*.36+gust*1.65)*(.85+.15*sin(world.x*.031));
    if(furnace_skill_count>0){
        vec4 skill_motion=furnace_skill_motion(world,clock); // 同一世界连续场，裁片接缝不使用各自 UV 摆动。
        displacement+=skill_motion.xy*bend; // 有机表面受压；金属仍只反光，不弯曲。
    }
    VERTEX+=inverse(basis)*displacement;
}
void fragment(){
    vec4 src=texture(TEXTURE,UV);
    vec2 delta=down_local*TEXTURE_PIXEL_SIZE;
    float a=part_alpha(TEXTURE,UV+delta*2.0,REGION_RECT,TEXTURE_PIXEL_SIZE);
    float b=part_alpha(TEXTURE,UV+delta*6.0,REGION_RECT,TEXTURE_PIXEL_SIZE);
    float rim=smoothstep(.25,.8,src.a)*(1.0-smoothstep(.18,.88,b));
    float sharp=(1.0-smoothstep(.12,.88,a))*rim;
    float lum=dot(src.rgb,vec3(.2126,.7152,.0722));
    vec3 light=vec3(1.0,.59,.24);
    vec3 base=src.rgb*body_tint.rgb;
    // 保留原本受击和冰冻颜色；低位边缘反光受身体当前乘色约束。
    vec3 reflected=light*vec3(.77,.58,.37)*rim*(.15+flux*.92)*(0.30+lum*.70);
    reflected+=vec3(1.0,.83,.53)*sharp*metal*pow(flux*.72,1.5)*.74;
    // 极薄的煤灰只随本场失光程度显现，不遮挡原物种颜色。
    float soot=hash(floor(UV/TEXTURE_PIXEL_SIZE/4.0))*.035*failure;
    float jl=john_irradiance(world_uv*vec2(1500.,750.)-vec2(200.,0.));
    reflected+=vec3(.55,.13,.79)*jl*(.16+.68*rim)*(.42+.58*lum);
    vec3 out_rgb=base*(1.0-soot)+reflected;
    if(em_active>.001)out_rgb=em_actor_material(out_rgb,src.rgb,world_uv*vec2(1500.,750.)-vec2(200.,0.),vec3(0.,-.25,.97),metal,rim);
    if(furnace_skill_count>0){
        vec2 world=world_uv*vec2(1500.,750.)-vec2(200.,0.); // 与源和桥面完全相同的世界采样点。
        vec4 detail=part_sample(TEXTURE,UV,REGION_RECT,TEXTURE_PIXEL_SIZE); // 替换旧单向alpha查询，不增加演员纹理采样数。
        vec2 part_uv=(UV-REGION_RECT.xy)/max(abs(REGION_RECT.zw),TEXTURE_PIXEL_SIZE)*2.-1.; // 原裁片局部范围，镜像通过世界梯度自动恢复。
        float curve=sqrt(max(.04,1.-dot(part_uv*vec2(.80,.65),part_uv*vec2(.80,.65)))); // 原裁片的浅弧面，只估入射方向，不形变身体。
        float relief=detail.a*.62+dot(detail.rgb,vec3(.2126,.7152,.0722))*.32+curve*.12; // 原轮廓和明暗保留衣褶/皮肤细节。
        vec2 slope=furnace_skill_gradient(relief,world)*18.; // 世界浅浮雕，不随截图分辨率改变高光方位。
        slope/=max(1.,length(slope)/1.8); // 黑描边的陡梯度有限，避免一像素尖亮刺。
        vec3 normal=normalize(vec3(-slope,1.)); // 每个表面朝向，而非整名演员共用一块均匀白色。
        vec3 diffuse=vec3(0.),specular=vec3(0.); // 当前片元的逐源漫反射与有机/金属高光。
        furnace_skill_surface(world,normal,metal,diffuse,specular);
        float ink=smoothstep(.025,.24,lum); // 深描边和衣料暗槽不被强光刷成同一浅色。
        vec3 albedo=mix(src.rgb,vec3(lum),.60); // 反射材料取原图与原亮度，避免状态乘色在材料和入射光上重复衰减。
        vec3 status=clamp(body_tint.rgb,vec3(0.),vec3(1.)); // 新增反射只受一次冰冻/眩晕乘色，base仍保留原状态。
        vec3 added=(diffuse*(vec3(.16)+albedo*.55)+specular*(.16+.62*metal))*ink*status; // 连续响应，没有0.90→2.25的整身白热开关。
        out_rgb=furnace_skill_resolve(out_rgb,added); // 只对新增光压高光，不把强命中演员硬截成浅绿白。
    }
    COLOR=vec4(clamp(out_rgb,0.0,1.0),src.a*body_tint.a);
}
