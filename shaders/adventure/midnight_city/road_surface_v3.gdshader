// 不日城 v0.3 独立湿路面：沥青与湿度沿世界路程滚动；反射只读取独立发光图集。
// 烘焙统一正交，层间采用明确的弱透视单应近似；far_projection须与临街楼底速度一致。
// 世界坐标只来自MODEL_MATRIX；不读取建筑base、SCREEN_UV、屏幕法线或深度。
shader_type canvas_item;
render_mode unshaded, blend_mix;

/** 可平铺的中性沥青纹理；只用其亮度调节道路底材，禁止混入楼影。 */
uniform sampler2D asphalt_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
/** 可平铺的线性R湿度图：0干、1湿；不使用source_color。 */
uniform sampler2D wetness_texture : hint_default_white, filter_linear_mipmap, repeat_enable;
/** 独立发光RGB图集，背景必须黑/透明；禁止传建筑base或屏幕截帧。 */
uniform sampler2D emission_atlas : source_color, hint_default_black, filter_linear_mipmap, repeat_disable;
/** 反射图集未绑定时设false，仍可使用两束局部灯的水面反光。 */
uniform bool emission_atlas_enabled = false;
/** 关闭全部发光反射；道路底材和车道线继续显示。 */
uniform bool reflections_enabled = true;
/** 关闭额外细颗粒，保留沥青贴图本身。 */
uniform bool detail_enabled = true;
/** 路面世界原点；Y是路沿，X只平移道路坐标系。 */
uniform vec2 road_origin = vec2(0.0, 390.0);
/** 路沿至近端的世界高度；默认对应390..800，须与实际路面四边形一致。 */
uniform float road_world_height : hint_range(1.0, 1600.0, 1.0) = 410.0;
/** 单应投影的横向中心，使用世界像素而非屏幕坐标。 */
uniform float road_center_x = 710.666667;
/** 远端相对48px/m基准的比例；例如临街18px/m就设0.375。 */
uniform float far_projection : hint_range(0.05, 2.0, 0.001) = 0.40;
/** 近端相对同一基准的比例，须大于等于远端。 */
uniform float near_projection : hint_range(0.05, 2.0, 0.001) = 1.0;
/** 地面纵深的正交压缩率，统一30度俯视使用sin30=0.5。 */
uniform float ground_vertical_scale : hint_range(0.05, 1.0, 0.001) = 0.5;
/** 统一公路行程，单位是48px/m基准的世界像素；正值使路纹向右流动。 */
uniform float travel_pixels = 0.0;
/** 暂停时由宿主停止更新的运动秒；不使用不受暂停控制的内建TIME。 */
uniform float motion_time = 0.0;
/** 一次沥青纹理平铺对应的未投影地面像素尺寸。 */
uniform vec2 asphalt_world_period = vec2(384.0, 384.0);
/** 一次湿度图平铺对应的未投影地面像素尺寸。 */
uniform vec2 wetness_world_period = vec2(520.0, 410.0);
/** 低饱和蓝灰道路底色；高饱和色仅来自局部反光。 */
uniform vec4 road_base_color : source_color = vec4(0.10, 0.135, 0.16, 1.0);
/** 路面细颗粒的相对幅度；远端按像素覆盖率自动减弱。 */
uniform float grain_strength : hint_range(0.0, 0.3, 0.005) = 0.07;
/** 全场湿度上限，实际湿度还乘R湿度图。 */
uniform float wetness_strength : hint_range(0.0, 1.0, 0.01) = 0.76;
/** 地面车道宽度；48px/m下144对应3米，不按画面Y等分。 */
uniform float lane_width : hint_range(1.0, 600.0, 1.0) = 144.0;
/** 车道数量，仅绘制内部边界；不把道路两侧画成虚线。 */
uniform int lane_count : hint_range(1, 10, 1) = 6;
/** 未投影地面的车道线全宽，最终由fwidth抗锯齿。 */
uniform float lane_line_width : hint_range(0.5, 12.0, 0.1) = 3.2;
/** 世界地面虚线周期。 */
uniform float dash_period : hint_range(1.0, 800.0, 1.0) = 240.0;
/** 同周期内亮起的虚线长度，内部会限制小于周期。 */
uniform float dash_length : hint_range(1.0, 600.0, 1.0) = 92.0;
/** 低对比路标色，避免白线抢走角色与灯具。 */
uniform vec4 lane_color : source_color = vec4(0.54, 0.59, 0.62, 0.50);
/** emission_atlas在世界中的原始发光图矩形(x,y,w,h)，应随所属街区移动。 */
uniform vec4 emission_world_rect = vec4(0.0, -210.0, 1900.0, 600.0);
/** 仅发光图集横向本来无缝时开启；单栋建筑图集保持false。 */
uniform bool emission_repeat_x = false;
/** 原始发光物的地面基线，用于上下镜像；一般等于该街区的路沿。 */
uniform float reflection_axis_y = 390.0;
/** 反射纵向伸展，1为同一正交投影中的精确地面镜像。 */
uniform float reflection_vertical_stretch : hint_range(0.1, 3.0, 0.01) = 1.0;
/** 发光图集反射总强度；仍受湿度、断裂和距离衰减约束。 */
uniform float reflection_strength : hint_range(0.0, 3.0, 0.01) = 0.55;
/** 路沿到近处反光衰减的世界距离，不是一块固定满屏亮罩。 */
uniform float reflection_reach : hint_range(1.0, 1200.0, 1.0) = 330.0;
/** 发光图集横向三点模糊的世界半宽。 */
uniform float reflection_blur : hint_range(0.0, 20.0, 0.1) = 3.5;
/** 暖色局部光源的世界锚点；应与建筑light_a_position相同。 */
uniform vec2 light_a_position = vec2(510.0, 260.0);
/** 暖色局部光源颜色；应与建筑light_a_color相同。 */
uniform vec4 light_a_color : source_color = vec4(1.0, 0.72, 0.44, 1.0);
/** 暖色局部光源亮度，0关闭该反光带。 */
uniform float light_a_energy : hint_range(0.0, 5.0, 0.01) = 1.15;
/** 冷色局部光源的世界锚点。 */
uniform vec2 light_b_position = vec2(1090.0, 190.0);
/** 冷色局部光源颜色。 */
uniform vec4 light_b_color : source_color = vec4(0.49, 0.74, 1.0, 1.0);
/** 冷色局部光源亮度，0关闭该反光带。 */
uniform float light_b_energy : hint_range(0.0, 5.0, 0.01) = 1.35;
/** 局部反光带的横向世界半宽。 */
uniform float local_band_width : hint_range(1.0, 180.0, 1.0) = 30.0;
/** 局部反光沿纵向散开的世界尺度。 */
uniform float local_band_length : hint_range(1.0, 700.0, 1.0) = 120.0;
/** 两条局部灯反光相对图集反光的亮度系数。 */
uniform float local_band_strength : hint_range(0.0, 2.0, 0.01) = 0.28;

// 道路片元的真实世界像素位置，不依赖视口或相机缩放。
varying vec2 world_position;
// 只保存节点调色，避免重复乘默认纹理。
varying vec4 vertex_tint;

// point是未投影的地面格点；返回稳定0..1细颗粒，随公路行程而不是屏幕移动。
float ground_hash(vec2 point) {
    return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

// source_world是发光图集中的世界取样位置；函数只采发光RGB，越界返回黑。
vec3 emission_at_world(vec2 source_world) {
    // 与源图完全相同的世界矩形映射，不使用道路UV猜测建筑位置。
    vec2 uv = (source_world - emission_world_rect.xy) / max(emission_world_rect.zw, vec2(0.001));
    // 纵向永不重复，防止窗灯复制到无穷远；横向只在显式无缝图集时重复。
    float coverage = step(0.0, uv.y) * step(uv.y, 1.0);
    if (emission_repeat_x) {
        uv.x = fract(uv.x);
    } else {
        coverage *= step(0.0, uv.x) * step(uv.x, 1.0);
    }
    // 发光图保留自身alpha；黑色/透明背景不会倒映成整面楼墙。
    vec4 emitted = texture(emission_atlas, clamp(uv, vec2(0.0), vec2(1.0)));
    return emitted.rgb * emitted.a * coverage;
}

// source为实际光源世界位置；ripple为水面横向扰动，返回窄而有纵向展宽的反光权重。
float local_reflection_band(vec2 source, float ripple) {
    // 反光中心与同一地面轴上的源光高度一一对应。
    float reflected_y = reflection_axis_y + (reflection_axis_y - source.y) * reflection_vertical_stretch;
    // 仅离路沿的深度增加少量横向扩散，不把窄灯带铺满整条路。
    float depth = max(world_position.y - reflection_axis_y, 0.0);
    // 高斯横向宽度带明确世界单位。
    float width = max(local_band_width, 1.0) * (1.0 + depth * 0.0012);
    // 源点和水面点都在世界空间，移动灯不会被相机缩放改变路径。
    float across = (world_position.x + ripple - source.x) / width;
    // 纵向宽峰保留灯具对应位置，避免无源的均匀发亮道路。
    float along = abs(world_position.y - reflected_y) / max(local_band_length, 1.0);
    return exp(-across * across) * exp(-along);
}

// 不覆盖VERTEX，仍由Godot执行原生画布投影。
void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
    vertex_tint = COLOR;
}

// 从同一单应变换还原地面；底材、湿度和车道线都使用该坐标。
void fragment() {
    // 局部道路纵向参数只负责求投影比例，不直接拿来等分车道。
    float depth = clamp((world_position.y - road_origin.y) / max(road_world_height, 1.0), 0.0, 1.0);
    // 保持合法比例；允许far==near退回正交地面。
    float far_scale = max(far_projection, 0.05);
    // 近端不小于远端，防止输入错误把纵向单应翻转。
    float near_scale = max(near_projection, far_scale);
    // 与临街底部速度相接的当前横向投影尺度。
    float projection = mix(far_scale, near_scale, depth);
    // 纵横共享同一分母，防止仅X透视而Y仍等距的错误地面。
    float inverse_span = 1.0 / far_scale - 1.0 / near_scale;
    // 同一地面深度的反投影比例；正交时直接使用线性深度。
    float ground_depth = depth;
    if (inverse_span > 0.00001) {
        ground_depth = (1.0 / far_scale - 1.0 / projection) / inverse_span;
    }
    // 未投影地面像素；正路程使远端以far_scale、近端以near_scale向右移动。
    vec2 ground = vec2((world_position.x - road_origin.x - road_center_x) / projection - travel_pixels,
        ground_depth * road_world_height / max(ground_vertical_scale, 0.05));
    // 中性材质与真实湿度使用各自平铺周期，但共享世界行程。
    vec3 asphalt = texture(asphalt_texture, ground / max(asphalt_world_period, vec2(1.0))).rgb;
    // 只借用中性纹理的细节亮度，由环境统一控制夜间道路色。
    float asphalt_luma = dot(asphalt, vec3(0.2126, 0.7152, 0.0722));
    // 湿度只来自道路专用线性mask。
    float wetness = clamp(texture(wetness_texture, ground / max(wetness_world_period, vec2(1.0))).r
        * wetness_strength, 0.0, 1.0);
    // 干湿底材有低幅明度区别，反光仍独立相加。
    vec3 surface = road_base_color.rgb * (0.70 + asphalt_luma * 0.60) * mix(1.0, 0.82, wetness);
    // 当前一个片元覆盖的地面范围，用于抑制远处细颗粒闪烁。
    float footprint = max(length(dFdx(ground)), length(dFdy(ground)));
    if (detail_enabled) {
        // 细颗粒不使用时间随机数，滚动时不会在原地闪烁。
        float grain = (ground_hash(floor(ground * 0.50)) - 0.5) * grain_strength;
        surface *= 1.0 + grain * (1.0 - smoothstep(2.0, 5.0, footprint));
    }
    // 最近的一条真实地面车道边界，0和lane_count两条外沿排除。
    float boundary = floor(ground.y / max(lane_width, 1.0) + 0.5);
    // 地面距离到该边界，不能用屏幕Y上的等宽分条替代。
    float lane_distance = abs(ground.y - boundary * max(lane_width, 1.0));
    // 导数抗锯齿在GL Compatibility可用；无需fwidthFine/Coarse。
    float lane_aa = max(fwidth(ground.y), 0.001);
    // 内部分隔线的有效范围。
    float lane_valid = step(1.0, boundary) * step(boundary, float(lane_count - 1));
    // 世界虚线的周期中心距离，和沥青共用travel_pixels。
    float period = max(dash_period, 1.0);
    // 对称周期可让每个虚线首尾都有抗锯齿。
    float dash_distance = abs(mod(ground.x + period * 0.5, period) - period * 0.5);
    // 虚线不能超过一个周期。
    float half_dash = clamp(dash_length, 0.0, period * 0.98) * 0.5;
    // 横向像素足迹用于虚线两端抗锯齿。
    float dash_aa = max(fwidth(ground.x), 0.001);
    // 两个方向都由真实地面距离构成线段。
    float marking = lane_valid * (1.0 - smoothstep(lane_line_width * 0.5 - lane_aa,
        lane_line_width * 0.5 + lane_aa, lane_distance))
        * (1.0 - smoothstep(half_dash - dash_aa, half_dash + dash_aa, dash_distance));
    surface = mix(surface, lane_color.rgb, marking * lane_color.a);
    if (reflections_enabled) {
        // 水面扰动有界，暂停只需停止宿主motion_time；不横向扭曲建筑本身。
        float ripple = sin(ground.y * 0.095 + motion_time * 1.2)
            * sin(ground.x * 0.017 + ground.y * 0.031) * (1.2 + wetness * 1.2);
        // 沿路面的细碎断裂，保留短段亮点而非整齐大色带。
        float breakup = 0.30 + 0.70 * smoothstep(-0.35, 0.70,
            sin(ground.y * 0.42 + sin(ground.x * 0.023) * 2.2 + motion_time * 0.9));
        // 源图在地面轴另一侧的同一世界点，1倍伸展即正交镜像。
        vec2 source_world = vec2(world_position.x + ripple,
            reflection_axis_y - (world_position.y - reflection_axis_y) / max(reflection_vertical_stretch, 0.1));
        // 三点采样只处理发光图，不取整栋楼体的颜色。
        vec3 reflected = vec3(0.0);
        if (emission_atlas_enabled) {
            reflected = emission_at_world(source_world) * 0.50
                + emission_at_world(source_world + vec2(reflection_blur, 0.0)) * 0.25
                + emission_at_world(source_world - vec2(reflection_blur, 0.0)) * 0.25;
            reflected *= reflection_strength;
        }
        reflected += light_a_color.rgb * local_reflection_band(light_a_position, ripple)
            * max(light_a_energy, 0.0) * local_band_strength;
        reflected += light_b_color.rgb * local_reflection_band(light_b_position, ripple)
            * max(light_b_energy, 0.0) * local_band_strength;
        // 路沿之后才有反光，并向近处衰减；湿度为0处严格无反光。
        float depth_on_road = max(world_position.y - reflection_axis_y, 0.0);
        // 路沿留出柔和接触带，不出现整条高亮接缝。
        float attenuation = smoothstep(0.0, 10.0, depth_on_road)
            * exp(-depth_on_road / max(reflection_reach, 1.0));
        surface += reflected * wetness * breakup * attenuation;
    }
    COLOR = vec4(surface * vertex_tint.rgb, road_base_color.a * vertex_tint.a);
}
