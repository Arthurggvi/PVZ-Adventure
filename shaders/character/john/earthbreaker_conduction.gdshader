shader_type canvas_item;
render_mode unshaded, blend_add;
uniform sampler2D platform : filter_linear, repeat_disable; // 复用实际钢板透明遮罩
uniform float age = -1.0; // 冲击发生后的物理时间
varying vec4 edge_data; // 两端传导距离、边长和实际导电权重
varying vec2 world; // 当前片元对应的世界坐标
void vertex(){edge_data=COLOR;world=VERTEX;}
void fragment(){
    float id=floor(UV.x*.25),len=edge_data.b*2048.; // UV 的整数段保存边编号，不依赖颜色存储精度。
    float u=UV.x-id*4.; // 当前钢梁内的归一化位置。
    float distance=min(edge_data.r*10000.+u*len,edge_data.g*10000.+(1.-u)*len);
    float local=age-distance/7031.25;
    float hit=exp(-max(local,0.)*2.3)*step(0.,local);
    float head=exp(-pow((local-.035)/(.029+.018*pow(sin(id*2.31),2.)),2.))*step(-.025,local);
    float secondary=exp(-pow((local-1.02-.065*sin(id*2.4))/.16,2.))*.70;
    float weight=edge_data.a; // 主梁1.0、立柱0.85、斜撑0.70，保留实际预览图的层次。
    float segment=floor(u*8.),along=fract(u*8.);
    float energy=(hit*.20+head*1.60+secondary)*weight*(.42+.58*pow(sin(id*2.57+segment*.83+age*15.),2.));
    // 各段采用独立弯折，亮芯在通道内断续放电，宽紫色余辉仍连续贯穿建筑。
    float zig=1.-abs(2.*along-1.);
    float bend=(.14+.13*sin(id*2.1+segment*.83+age*30.))*sin(segment*2.4+id)*zig;
    float d=abs(UV.y-bend);
    float hotspot=.55+.45*pow(.5+.5*sin(id*4.83+u*39.-local*42.),2.);
    float break_up=smoothstep(.02,.13,along)*(1.-smoothstep(.87,.99,along));
    float spine=exp(-pow(d/(.05+.018*head),2.))*(.36+.64*break_up)*hotspot;
    float sheath=exp(-pow(d/(.24+.10*head),2.));
    float halo=exp(-pow(d/.72,2.))*.33;
    vec2 uv=(world+vec2(200.,0.))/vec2(1500.,750.);
    float metal=texture(platform,clamp(uv,0.,1.)).a;
    vec3 light=energy*((vec3(1.6,1.2,1.8)*spine+vec3(.96,.21,1.16)*sheath*1.16)*metal+vec3(.66,.10,1.)*halo);
    COLOR=vec4(light,1.);
}
