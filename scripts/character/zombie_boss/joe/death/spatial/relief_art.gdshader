shader_type canvas_item;
render_mode unshaded, blend_mix;
uniform int relief_layer=0;
// 以实际支撑点和与网格相同的传播时钟计算掠过桥沿的反光；负时龄表示静止。
uniform vec2 impact_foot=vec2(0.);
uniform float impact_age=-1.;
uniform float impact_gain=0.;
#include "res://shaders/character/john/earthbreaker_lens.gdshaderinc"
#include "res://shaders/adventure/wonderland/john_furnace_visual.gdshaderinc"
#include "res://shaders/adventure/wonderland/furnace_skill_lights.gdshaderinc"
#define EM_SWEEP_VERTEX
#include "res://scripts/character/zombie_boss/joe/phase_two/emergency_light.gdshaderinc"
uniform vec4 john_feet = vec4(-10000.);
uniform float john_contact = 0.;
uniform sampler2D platform : filter_linear_mipmap, repeat_disable;
// Low-frequency illumination and full-resolution optical silhouette are separate.
uniform sampler2D disk : filter_linear, repeat_disable;
uniform sampler2D disk_detail : filter_linear, repeat_disable;
uniform bool disk_detail_enabled=false;
uniform sampler2D optical : filter_linear, repeat_disable;
uniform float elapsed = 0.0;
uniform float event_age = -9.0;
uniform float flash = 0.0;
uniform float after_flash = 0.0;
uniform float failure = 0.0;
uniform vec4 levels = vec4(0.0);
uniform vec2 collapse_age = vec2(-1.0);
uniform vec2 view_shift = vec2(0.0);
uniform bool optical_enabled = true;
vec3 inverse_film(vec3 rgb){
    vec3 y=min(pow(rgb,vec3(2.2)),vec3(0.985));
    vec3 a=2.51-2.43*y, c=0.03-0.59*y;
    return (-c+sqrt(c*c+4.0*a*0.14*y))/(2.0*a*0.78);
}
vec3 film(vec3 x){
    vec3 z=max(x*0.78,vec3(0.0));
    return pow(clamp((z*(2.51*z+0.03))/(z*(2.43*z+0.59)+0.14),0.0,1.0),vec3(1.0/2.2));
}
vec3 decode_light(vec3 x){ return min(x,vec3(0.995))/max(vec3(0.005),1.0-x); }
float gauss(vec2 p, vec2 s){ vec2 a=p/s;return exp(-0.5*dot(a,a)); }
vec3 trace_light(vec2 uv,float layer){
    if(!optical_enabled||any(lessThan(uv,vec2(0.0)))||any(greaterThan(uv,vec2(1.0)))){return vec3(0.0);}
    vec2 p=vec2(uv.x,clamp(uv.y,0.012,0.988)*0.5+layer*0.5);
    vec2 d=1.0/vec2(textureSize(optical,0));
    vec3 a=texture(optical,p).rgb;
    vec3 b=(texture(optical,p+vec2(d.x,0)).rgb+texture(optical,p-vec2(d.x,0)).rgb+texture(optical,p+vec2(0,d.y)).rgb+texture(optical,p-vec2(0,d.y)).rgb)*0.25;
    vec3 c=(texture(optical,p+vec2(d.x*2.8,0)).rgb+texture(optical,p-vec2(d.x*2.8,0)).rgb+texture(optical,p+vec2(0,d.y*2.8)).rgb+texture(optical,p-vec2(0,d.y*2.8)).rgb)*0.25;
    float head=(a.b*0.75+b.b*0.72)*4.0, fast=(a.r*0.72+b.r*0.75)*3.4, slow=(b.g*0.73+c.g*0.60)*2.6;
    return head*vec3(1.0,0.65,0.26)+fast*vec3(1.0,0.43,0.13)+slow*vec3(1.0,0.19,0.032)+c.b*vec3(0.55,0.17,0.03);
}
float edge_sign(vec2 p,vec2 a,vec2 b){vec2 d=b-a;return (d.x*(p.y-a.y)-d.y*(p.x-a.x))/max(length(d),0.00001);}
float fragment_mask(vec2 p,int i){
    vec2 a=i==0?vec2(.335,.278):vec2(.697,.827);
    vec2 b=i==0?vec2(.367,.307):vec2(.738,.775);
    vec2 c=i==0?vec2(.363,.333):vec2(.748,.797);
    vec2 d=i==0?vec2(.329,.302):vec2(.707,.852);
    return smoothstep(-.001,.001,min(min(edge_sign(p,a,b),edge_sign(p,b,c)),min(edge_sign(p,c,d),edge_sign(p,d,a))));
}
void vertex(){em_sweep_a=em_sweep_group(0);em_sweep_b=em_sweep_group(4);}
void fragment(){
    vec2 uv=clamp(UV,vec2(0.0),vec2(1.0)), off=uv-vec2(0.58,0.43);
    vec2 ray=off*vec2(960.0,480.0);
    float n=length(ray), impact=39.0/sqrt(1.0-2.0/39.0)*n/length(vec2(637.5,n));
    float shadow=smoothstep(5.23,5.35,impact);
    vec2 em_world=uv*vec2(1500.,750.)-vec2(200.,0.);
    float supply=em_power(em_world);
    vec4 disc=disk_detail_enabled?texture(disk_detail,uv):texture(disk,uv);
    vec3 rgb=decode_light(disc.rgb);
    vec2 d=1.0/vec2(textureSize(disk,0));
    vec3 near_halo=vec3(0.0), wide=vec3(0.0);
    for(int i=0;i<4;i++){
        float a=float(i)*1.5707963+0.785398;
        vec2 axis=vec2(cos(a),sin(a));
        near_halo+=min(decode_light(texture(disk,clamp(uv+axis*d*3.2,0.0,1.0)).rgb),vec3(3.0));
        wide+=min(decode_light(texture(disk,clamp(uv+axis*d*14.0,0.0,1.0)).rgb),vec3(2.0));
    }
    vec3 bloom=(near_halo*0.046+wide*0.047)*smoothstep(4.65,5.5,impact);
    float refraction=gauss(off,vec2(0.32,0.44))*(0.00085+failure*0.0024);
    vec2 warp=vec2(sin(uv.y*95.0+elapsed*1.4),cos(uv.x*74.0-elapsed*1.3))*refraction;
    vec3 bg=vec3(0.);
    if(relief_layer==0){
        bg=inverse_film(texture(TEXTURE,clamp(uv+warp,0.0,1.0)).rgb);
        vec3 fallen=vec3(0.0);
        float fallen_mask=0.0;
        for(int i=0;i<2;i++){
            float age=i==0?collapse_age.x:collapse_age.y;
            if(age>=0.0){
                vec2 center=i==0?vec2(.3485,.305):vec2(.7225,.813);
                float cut=fragment_mask(uv+warp,i)*smoothstep(0.0,.15,age);
                vec3 repair=inverse_film((texture(TEXTURE,uv+warp+vec2(.0,.035)).rgb+texture(TEXTURE,uv+warp-vec2(.0,.035)).rgb)*.5);
                bg=mix(bg,repair*.63,cut);
                if(age<2.6){
                    float k=clamp(age/2.6,0.0,1.0);
                    vec2 pos=vec2(mix(center.x,.57,smoothstep(0.0,1.0,k)),center.y+.12*age+.06*age*age);
                    float angle=-age*.6283185;
                    vec2 delta=(uv-pos)/max(.11,1.0-age*.29);
                    vec2 src=center+vec2(cos(angle)*delta.x-sin(angle)*delta.y,sin(angle)*delta.x+cos(angle)*delta.y);
                    float m=fragment_mask(src,i)*(1.0-k);
                    fallen+=inverse_film(texture(TEXTURE,clamp(src,0.0,1.0)).rgb)*m;
                    fallen_mask=max(fallen_mask,m);
                }
            }
        }
        bg=mix(bg,fallen/max(fallen_mask,.001),fallen_mask);
        float nearcore=gauss(off,vec2(0.41,0.41));
        bg*=0.85-0.43*nearcore;
        float zone=levels.x*gauss(uv-vec2(0.37,0.10),vec2(0.21,0.19))*0.68+levels.y*gauss(uv-vec2(0.66,0.56),vec2(0.23,0.29))*0.83+levels.z*gauss(uv-vec2(0.44,0.88),vec2(0.28,0.25))*0.97+levels.w*gauss(uv-vec2(0.82,0.20),vec2(0.23,0.36))*0.95;
        bg*=clamp(1.0-0.64*failure-0.78*zone*clamp((bg.r-bg.b*1.6)*1.7,0.0,1.0),0.12,1.0);
    }
    // Reuse the same real lamp/air/storm samples across wall, deck and optical response.
    vec4 fg=texture(platform,uv);
    vec3 emergency_air=vec3(0.),emergency_storm=vec3(0.),deck_incident=vec3(0.);
    if(em_active>.001){
        vec3 art=relief_layer==0?texture(TEXTURE,uv).rgb:vec3(0.);
        vec3 deck_normal=vec3(0.,-.42,.85);
        bool has_deck=fg.a>0. && relief_layer!=0;
        if(has_deck){
            vec2 texel=1./vec2(1536.,768.);
            float lum=em_luma(fg.rgb);
            float dx=lum-em_luma(texture(platform,clamp(uv+vec2(texel.x,0.),0.,1.)).rgb);
            float dy=lum-em_luma(texture(platform,clamp(uv+vec2(0.,texel.y),0.,1.)).rgb);
            deck_normal=normalize(vec3(dx*5.,-.42+dy*5.,.85));
        }
        vec3 wall_incident;
        em_scene_light(em_world,normalize(vec3(.32*sin(uv.x*35.),-.35,.85)),deck_normal,relief_layer==0,has_deck&&relief_layer!=0,wall_incident,deck_incident,emergency_air);
        emergency_storm=storm_radiance(em_world);
        if(relief_layer==0)bg=em_resolve_material(bg,art,supply,wall_incident,emergency_storm,.42);
    }
    float along=dot(off,vec2(0.454,0.891));
    float sweep=exp(-0.5*pow(abs((along-event_age*0.62)/0.20),2.0))*exp(-0.5*pow(abs((event_age+0.21)/0.54),2.0));
    float flux=clamp((near_halo.r+wide.r)*0.045+sweep*0.55*(earthbreaker_active?0.0:1.0),0.0,1.9);
    vec3 under=rgb+bloom+bg*(1.0-max(disc.a,clamp(rgb.r*0.38,0.0,0.92)))+bg*flux*0.20*shadow;
    // Native transport, steam and warning lights are exactly zero without supply.
    if(supply!=0. && shadow!=0. && disc.a!=1. && relief_layer==0){
    for(int i=0;i<5;i++){
        float k=float(i), travel=fract(elapsed*0.15+k*0.27);
        vec2 start=vec2(0.21+0.12*k,0.12+0.18*mod(k,4.0));
        vec2 end=start+vec2(0.095,-0.12+0.045*mod(k,3.0));
        float lamp=gauss(uv-mix(start,end,travel),vec2(0.0023,0.0034))*(1.0-levels.z);
        under+=lamp*vec3(0.8,0.43,0.12)*shadow*(1.0-disc.a)*supply;
    }
    for(int i=0;i<4;i++){
        float k=float(i);vec2 vent=vec2(i<2?0.06+0.17*k:0.79+0.12*(k-2.0),0.18+0.19*k);
        float age=fract(elapsed*0.38+k*0.27);
        vec2 center=vent+vec2(0.015*sin(k+age*3.0),-0.14*age);
        float steam=gauss(uv-center,vec2(0.012+age*0.019,0.021+age*0.04))*sin(age*3.14159)*(0.065+levels.x*0.12);
        float warning=gauss(uv-vent,vec2(0.024,0.05))*levels.x*pow(0.5+0.5*sin(elapsed*3.0+k),3.0);
        float arc=gauss(uv-vent-vec2(0.012,-0.034),vec2(0.006,0.017))*levels.y*exp(-pow(abs((mod(elapsed+k*0.77,4.7)-0.35)/0.11),2.0));
        under+=(steam*vec3(0.33,0.30,0.25)+warning*vec3(0.24,0.011,0.005)+arc*vec3(0.30,0.65,1.0))*shadow*(1.0-disc.a)*supply;
    }
    }
    vec2 history_uv=uv-view_shift;
    vec3 far=relief_layer==0?trace_light(history_uv,0.0)*shadow:vec3(0.);
    vec3 metal=relief_layer!=0?inverse_film(fg.rgb)*0.76:vec3(0.);
    metal*=1.0-0.51*failure;
    metal*=1.0+flux*vec3(0.40,0.24,0.13);
    metal+=flux*vec3(0.0528,0.0228,0.0065);
    vec3 near=trace_light(history_uv,1.0);
    float play=smoothstep(0.10,0.17,uv.x)*(1.0-smoothstep(0.82,0.90,uv.x))*smoothstep(0.10,0.19,uv.y)*(1.0-smoothstep(0.79,0.88,uv.y));
    near*=1.0-0.34*play-0.21*fg.a*play;
    near/=1.0+max(0.0,near.r-1.15)*0.55*play;
    if(em_active>.001){
        far*=mix(1.,em_disk_power*.65,em_active);
        near*=mix(1.,em_disk_power*.45,em_active);
        if(relief_layer!=0 && fg.a>0.){
            metal=em_resolve_material(metal,fg.rgb,supply,deck_incident,emergency_storm,1.35);
            metal+=deck_incident*.13*smoothstep(.18,.85,fg.a);
        }
        under+=emergency_air*shadow*(1.-disc.a*.72);
        under+=emergency_storm*shadow*(1.-disc.a*.55)*.42;
    }
    metal=eb_metal(metal);
    under*=1.0-.72*earthbreaker.x-.30*earthbreaker.y;
    far=eb_trails(far);near=eb_trails(near);
    vec2 world=uv*vec2(1500.,750.)-vec2(200.,0.);
    if(relief_layer!=0 && john_contact>.001){
        float foot=gauss(world-john_feet.xy-vec2(0.,2.),vec2(26.,7.));
        foot+=gauss(world-john_feet.zw-vec2(0.,2.),vec2(26.,7.));
        float occlusion=clamp(foot*john_contact,0.,1.);
        metal*=1.-.57*occlusion;
    }
    float jl=john_irradiance(world);
    metal*=1.+vec3(.34,.065,.50)*jl;
    metal+=vec3(.29,.064,.45)*jl;
    under+=vec3(.085,.016,.13)*jl;
    if(relief_layer!=0 && furnace_skill_count>0 && fg.a>.001){
        vec4 skill=furnace_skill_sample(world); // 同一真实世界坐标上的 RGB 辐照与压力。
        vec2 texel=1./vec2(textureSize(platform,0)); // 原平台纹理的单像素步长。
        if(skill.a!=0.){
            vec4 motion=furnace_skill_motion(world,elapsed); // 微位移和加权入射方向。
            vec3 pressed=texture(platform,clamp(uv+motion.xy/vec2(1500.,750.)*.40,0.,1.)).rgb; // 内部受压微扰，不移动平台遮罩。
            vec3 ratio=clamp((pressed+.04)/(fg.rgb+.04),vec3(.7),vec3(1.3)); // 保留现有暖光与 John 光的纹理调制比例。
            metal*=mix(vec3(1.),ratio,skill.a*.35);
        }
        float plate_luma=dot(fg.rgb,vec3(.2126,.7152,.0722)); // 原钢板纹理仍决定铆钉、划痕与暗槽。
        vec4 plate_x=texture(platform,clamp(uv-vec2(texel.x,0.),0.,1.)); // 复用原横向邻域读取，不采战斗画面。
        vec4 plate_y=texture(platform,clamp(uv-vec2(0.,texel.y),0.,1.)); // 复用原纵向邻域读取，alpha区分真实桥沿与空洞。
        vec2 gradient=vec2(plate_luma*fg.a-dot(plate_x.rgb,vec3(.2126,.7152,.0722))*plate_x.a,plate_luma*fg.a-dot(plate_y.rgb,vec3(.2126,.7152,.0722))*plate_y.a)/max(texel*vec2(1500.,750.),vec2(.01)); // 按世界像素还原浅表面梯度。
        if(any(greaterThan(skill.rgb,vec3(0.)))){
        vec3 normal=normalize(vec3(-gradient.x*4.,-.52-gradient.y*4.,.85)); // 桥面向上接光，背向切面降低反射而非一圈均匀蓝斑。
        vec3 diffuse=vec3(0.),specular=vec3(0.); // 每个源分别作用于同一钢板法线。
        furnace_skill_surface(world,normal,1.,diffuse,specular);
        float strength=max(diffuse.r,max(diffuse.g,diffuse.b)); // 实际有限入射，不另造屏幕曝光开关。
        float influence=strength/(1.+strength); // 平滑控制局部烘焙暖光的替换比例。
        vec3 neutral=vec3(dot(metal,vec3(.2126,.7152,.0722))); // 只取当前原HDR亮度，保留所有钢板纹理起伏。
        metal=mix(metal,neutral,influence*.34); // 强技能局部减少烘焙橙色压制，源外完全保持原熔炉。
        vec3 albedo=mix(vec3(plate_luma),fg.rgb,.25); // 金属反射与烘焙照明分开，锈色仍保留四分之一。
        float receiver=smoothstep(.05,.65,fg.a); // 反光只落在真实桥面，空隙和透明桥缘不产生蓝色遮罩。
        float detail=smoothstep(.02,.35,plate_luma); // 暗槽保持暗，亮铆钉和切面承担反射。
        metal+=(diffuse*(vec3(.07)+albedo*.75)*detail+specular*(.12+plate_luma*.65))*receiver; // 在原HDR/film前作材质反射，不把LDR蓝色直接贴上场景。
        }
    }
    vec3 layer=relief_layer==0?under+far:metal;
    if(relief_layer!=0 && impact_age>=0. && fg.a>.001){
        float radius=length((em_world-impact_foot)*vec2(1.,1.9)); // 与顶面网格一致的传播距离。
        float lag=impact_age-radius/1260.; // 镜面高光先于金属的最大挠度。
        float crest=smoothstep(-.060,.012,lag)*(1.-smoothstep(.018,.15,lag)); // 近边高光窄，后缘逐渐熄灭。
        float wake=smoothstep(.02,.12,lag)*(1.-smoothstep(.16,.54,lag)); // 波头掠过后显出板底背光面。
        float grain=dot(fg.rgb,vec3(.2126,.7152,.0722)); // 让原画的钢板纹理、铆钉和接缝参与显影。
        float polished=smoothstep(.055,.59,grain); // 锈蚀和凹槽的反射弱于磨亮的桥棱。
        if(relief_layer==1){
            layer=layer*(1.-wake*.48)+crest*impact_gain*(vec3(.016,.24,.78)+vec3(.89,1.32,1.65)*polished)*(.18+polished);
        }else{
            layer=layer*(1.-wake*.72)+crest*impact_gain*vec3(.038,.29,.83)*polished;
        }
    }
    vec2 sweep_center=vec2(0.55,0.49)+event_age*vec2(0.55,-0.28);
    vec2 p=uv-sweep_center;
    vec2 axis=vec2(dot(p,vec2(0.891,-0.454)),dot(p,vec2(0.454,0.891)));
    float glare=(flash==0.||supply==0.)?0.:flash*(0.11*gauss(p,vec2(0.43,0.59))+0.34*gauss(axis,vec2(0.20,0.075))+0.074*gauss(axis,vec2(0.75,0.016)));
    vec3 out_color=(layer+near)*(1.0+(0.13*flash-0.25*after_flash)*mix(1.,supply,em_active))+glare*vec3(1.0,0.73,0.38)*supply;
    if(em_active>.001){
        out_color+=emergency_air*(.18+.35*fg.a);
        if(relief_layer==1){vec4 fixture=em_fixture(em_world);out_color=mix(out_color,fixture.rgb,fixture.a);fg.a=max(fg.a,fixture.a);}
    }
    if(earthbreaker_active){out_color=layer+near;}
    COLOR=vec4(film(out_color)*(relief_layer==2?.52:1.),relief_layer==0?1.:fg.a);
}
