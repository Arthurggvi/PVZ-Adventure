// 共享技能光场：所有位置、距离和形变均使用世界像素；不采屏幕、不新建纹理。
// 当前有限源数，零时循环立即退出，旧熔炉/John 通道保持原值。
uniform int furnace_skill_count = 0;
// xy 为世界位置，z 为有限作用半径，w 为非负增益；最多八源。
uniform vec4 furnace_skill_sources[8];
// rgb 为每个 owner 的独立颜色，a 为局部场压 0～1。
uniform vec4 furnace_skill_tints[8];

// world 为采样点，source 为世界光源；作用半径外严格为零，避免全屏统一染色。
float furnace_skill_weight(vec2 world, vec4 source) {
    vec2 radial = (world - source.xy) / max(source.z, 1.0); // 归一化径向距离。
    float edge = max(0.0, 1.0 - dot(radial, radial)); // 有界且边缘平滑的体积衰减。
    return edge * edge * source.w;
}

// 返回 RGB 辐照与局部场压；不同 owner 独立贡献，零源返回严格零。
vec4 furnace_skill_sample(vec2 world) {
    vec4 field = vec4(0.0); // 有限叠加的环境辐照与压力。
    for (int i = 0; i < 8; i++) { // 固定 GPU 上限，Compatibility 可静态展开。
        if (i >= furnace_skill_count) { break; }
        float weight = furnace_skill_weight(world, furnace_skill_sources[i]); // 当前源的空间衰减。
        field += furnace_skill_tints[i] * weight;
    }
    return vec4(min(field.rgb, vec3(2.4)), clamp(field.a, 0.0, 1.0));
}

// world 为世界位置，sample_clock 为原场景游戏时钟；xy 为连续微位移，zw 为朝向光源的方向。
// 所有身体裁片采样同一世界场，不移动角色节点、碰撞体或战斗脚点。
vec4 furnace_skill_motion(vec2 world, float sample_clock) {
    vec2 displacement = vec2(0.0); // 有机表面受压的像素位移，末尾限制到 1.65 像素。
    vec2 direction = vec2(0.0); // 多源加权朝向，供表面方向性反光使用。
    for (int i = 0; i < 8; i++) { // 同一固定槽数，不依技能粒子数增大。
        if (i >= furnace_skill_count) { break; }
        vec2 delta = furnace_skill_sources[i].xy - world; // 真实源到采样点的世界方向。
        float weight = furnace_skill_weight(world, furnace_skill_sources[i]); // 有限体积影响。
        if (weight <= 0.0) { continue; } // 半径外严格零；跳过归一化、正弦和压力计算。
        float radial_length = max(length(delta), 1.0); // 防止光心除零。
        vec2 axis = delta / radial_length; // 朝光的单位方向。
        float pressure = weight * furnace_skill_tints[i].a; // 只响应本源所属 owner 的场压。
        direction += axis * weight;
        displacement -= axis * pressure * (0.55 + 0.45 * sin(radial_length * 0.045 - sample_clock * 8.0));
    }
    displacement /= max(1.0, length(displacement) / 1.65);
    direction /= max(length(direction), 0.001);
    return vec4(displacement, direction);
}

// height是原图alpha/亮度形成的浅浮雕，world是同一片元的世界位置；仅在fragment调用。
// 用世界坐标雅可比还原梯度，镜像、裁片转动和相机缩放不改变入射方向。
vec2 furnace_skill_gradient(float height, vec2 world) {
    vec2 dx = dFdx(world); // 屏幕横向一步对应的世界位移。
    vec2 dy = dFdy(world); // 屏幕纵向一步对应的世界位移。
    float determinant = dx.x * dy.y - dx.y * dy.x; // 正负均合法，零只可能来自退化绘制。
    vec2 slope = vec2(dFdx(height), dFdy(height)); // 同一原像素场的屏幕导数，不新增邻域纹理。
    if (abs(determinant) < 0.000001) { return vec2(0.0); }
    return vec2(slope.x * dy.y - slope.y * dx.y, slope.y * dx.x - slope.x * dy.x) / determinant;
}

// world/normal使用同一世界坐标；metal区分有机宽反射与铁器窄反射，不新增光源或强度。
// diffuse/specular分别返回有限辐照，保留各源方位，不能先合并相反方向再把整个演员刷白。
void furnace_skill_surface(vec2 world, vec3 normal, float metal, out vec3 diffuse, out vec3 specular) {
    diffuse = vec3(0.0); specular = vec3(0.0);
    for (int i = 0; i < 8; i++) { // 复用原八槽；原半径外严格零，不增加任何离屏缓冲。
        if (i >= furnace_skill_count) { break; }
        vec4 source = furnace_skill_sources[i]; // 原同帧位置、半径与增益。
        float weight = furnace_skill_weight(world, source); // 与原光池相同的有限衰减。
        if (weight <= 0.0001) { continue; }
        vec3 ray = normalize(vec3(source.xy - world, max(22.0, source.z * 0.18))); // 小出屏高度避免贴面光心方向退化，不改变覆盖范围。
        float incidence = dot(normal, ray); // 真实来光侧亮，背光侧只保留低量散射。
        float facing = max(incidence, 0.0); // 镜面反射不得穿过背向表面。
        float wrap = max(0.0, (incidence + 0.18) / 1.18); // 柔和半影，避免裁片法线在光侧形成硬分界。
        float halfway = max(0.0, dot(normal, normalize(ray + vec3(0.0, 0.0, 1.0)))); // 朝观察者的半程方向。
        float broad = halfway * halfway; broad *= broad; // 有机表面的四次宽高光，免逐源pow。
        float narrow = broad * broad; narrow *= narrow; // 铁器保留十六次窄高光。
        vec3 tint = furnace_skill_tints[i].rgb; // 仍用来源的银蓝、紫或琥珀，不设整场统一颜色。
        vec3 highlight = mix(tint, vec3(max(tint.r, max(tint.g, tint.b))), 0.12); // 高光略去饱和，保留来源主色。
        diffuse += tint * weight * (0.14 + 0.86 * wrap);
        specular += highlight * weight * mix(broad, narrow, metal) * facing;
    }
    diffuse = min(diffuse, vec3(2.4)); specular = min(specular, vec3(2.4)); // 沿用原共享辐照上限，不靠抬源增益补融合。
}

// base是已完成原环境/状态着色的颜色，added是新增材质反射；只压新增高光，不抹掉原纹理。
vec3 furnace_skill_resolve(vec3 base, vec3 added) {
    vec3 original = clamp(base, 0.0, 1.0); // 与无技能源时的旧输出一致。
    vec3 reflected = max(added, vec3(0.0)); // 有限非负反射，不倒扣原生状态颜色。
    return original + (vec3(1.0) - original) * reflected / (vec3(1.0) + reflected); // 平滑使用各色剩余亮度空间，避免硬clamp漂平。
}
