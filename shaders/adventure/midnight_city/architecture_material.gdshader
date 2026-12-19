// 不日城 v0.3 模型材质：同 UV 底材/法线/遮罩与可选真实漫反射响应，共用世界像素光源。
// base 为 sRGB；normal 为线性摄影机空间 XYZ；mask 为线性 R粗糙/G暖光/B冷光/A实体透明度。
// 摄影机法线 X向右、Y向上、Z朝镜头。节点只做等比缩放和平移；UV 镜像须同步 normal_axis_sign。
// 不读取屏幕、不改原生角色材质；来源：Godot 4.7 CanvasItem shaders / Shading language。
shader_type canvas_item;
render_mode unshaded, blend_mix;

/** 中性底色与弱几何明暗；须与节点显示的 base 以及另两通道共享尺寸、裁切和 UV。 */
uniform sampler2D base_texture : source_color, filter_linear_mipmap, repeat_disable;
/** 线性 0..1 的摄影机空间法线；禁止 source_color、NORMAL_MAP 自动坐标转换。 */
uniform sampler2D normal_texture : filter_linear_mipmap, repeat_disable;
/** 线性材质数据：R粗糙度、G暖发光、B冷发光、A实体透明度。 */
uniform sampler2D material_mask : filter_linear_mipmap, repeat_disable;
/** 可选真实Spot漫反射响应：线性R暖光/G冷光；默认黑，不做source_color转换。 */
uniform sampler2D lighting_texture : hint_default_black, filter_linear_mipmap, repeat_disable;
/** 真实几何漫反射响应的亮度倍率；不含镜面高光。 */
uniform float light_map_strength : hint_range(0.0, 5.0, 0.01) = 1.4;
/** 可选真实发光RGB，用于保留车辆红色尾灯等原始灯色。 */
uniform sampler2D emission_color_texture : source_color, hint_default_black, filter_linear_mipmap, repeat_disable;
/** 仅车辆启用真实发光RGB；建筑房间继续使用G/B分类遮罩。 */
uniform bool use_emission_color_texture = false;
/** 仅极近檐角使用的横向快门全宽，单位为世界像素；0完全关闭，主楼保持清晰。 */
uniform float shutter_world_pixels : hint_range(0.0, 8.0, 0.25) = 0.0;
/** 全城一致的低饱和环境色，只调底材，不给所有楼面增加发光。 */
uniform vec4 environment_tint : source_color = vec4(0.76, 0.84, 0.92, 1.0);
/** 环境底照度；强弱对比主要留给局部光源。 */
uniform float ambient_strength : hint_range(0.0, 2.0, 0.01) = 0.66;
/** 关闭后不读取法线，局部照明按正对镜头的平面计算。 */
uniform bool normal_enabled = true;
/** 只关闭材质高光，保留底图、漫反射与实体透明边界。 */
uniform bool specular_enabled = true;
/** 同时关闭两个移动点光，保留环境底照度和窗灯。 */
uniform bool local_lights_enabled = true;
/** 关闭材质窗灯发光；不会抹掉 base 中的实体窗框。 */
uniform bool emission_enabled = true;
/** 仅 UV 翻转时使用：水平镜像设(-1,1)；默认节点不得旋转或非等比拉伸。 */
uniform vec2 normal_axis_sign = vec2(1.0, 1.0);
/** 局部漫反射相对底色的增量。 */
uniform float diffuse_gain : hint_range(0.0, 3.0, 0.01) = 0.95;
/** 光滑玻璃与湿金属的局部高光增量；粗糙面会自动衰减。 */
uniform float specular_gain : hint_range(0.0, 3.0, 0.01) = 0.56;
/** 仅 G/B 发光蒙版范围内生效；不把整栋楼漂白。 */
uniform float emission_strength : hint_range(0.0, 5.0, 0.01) = 1.45;
/** 暖色房间和灯具的统一发光色。 */
uniform vec4 warm_emission_color : source_color = vec4(1.0, 0.73, 0.42, 1.0);
/** 冷色广告和灯具的统一发光色。 */
uniform vec4 cool_emission_color : source_color = vec4(0.45, 0.76, 1.0, 1.0);
/** A 光源的世界像素位置，与 MODEL_MATRIX 输出使用同一坐标。 */
uniform vec2 light_a_position = vec2(510.0, 260.0);
/** A 光源的局部颜色，不参与环境底色。 */
uniform vec4 light_a_color : source_color = vec4(1.0, 0.72, 0.44, 1.0);
/** A 光源在投影平面内的有限影响半径，单位为世界像素。 */
uniform float light_a_radius : hint_range(1.0, 1600.0, 1.0) = 280.0;
/** A 光源朝镜头方向的虚拟深度，单位与世界像素相同。 */
uniform float light_a_depth : hint_range(1.0, 1200.0, 1.0) = 170.0;
/** A 光源亮度；设0可独立关闭。 */
uniform float light_a_energy : hint_range(0.0, 5.0, 0.01) = 1.15;
/** B 光源的世界像素位置。 */
uniform vec2 light_b_position = vec2(1090.0, 190.0);
/** B 光源的局部冷光颜色。 */
uniform vec4 light_b_color : source_color = vec4(0.49, 0.74, 1.0, 1.0);
/** B 光源在投影平面内的有限影响半径。 */
uniform float light_b_radius : hint_range(1.0, 1600.0, 1.0) = 340.0;
/** B 光源朝镜头方向的虚拟深度。 */
uniform float light_b_depth : hint_range(1.0, 1200.0, 1.0) = 220.0;
/** B 光源亮度；设0可独立关闭。 */
uniform float light_b_energy : hint_range(0.0, 5.0, 0.01) = 1.35;
/** 由环境按深度统一提供的空气颜色。 */
uniform vec4 atmosphere_color : source_color = vec4(0.12, 0.16, 0.20, 1.0);
/** 当前整块建筑的空气混合量；不使用屏幕 Y 猜测世界深度。 */
uniform float atmosphere_amount : hint_range(0.0, 1.0, 0.01) = 0.0;

// 顶点投影前的实际世界像素位置，用于跨建筑连续追光。
varying vec2 world_position;
// 保存纯顶点/节点调色，防止 fragment 的 COLOR 再乘一次默认纹理。
varying vec4 vertex_tint;
// 完整贴图UV横向对应的世界宽度，排除相机缩放，保证快门宽度有真实世界单位。
varying float world_width_per_uv;

// 输出有限范围局部光；albedo是中性底材，surface_normal是摄影机法线，roughness是材质粗糙度。
// light_position为世界锚点，light_color为光色，radius为平面半径，depth朝镜头为正，energy为增量亮度。
vec3 local_illumination(vec3 albedo, vec3 surface_normal, float roughness,
        vec2 light_position, vec3 light_color, float radius, float depth, float energy) {
    // 世界 Y 向下；只在这里转为摄影机法线的 Y 向上。
    vec2 delta_world = light_position - world_position;
    // 有限支撑的平方距离：半径外完全为0，不给全楼罩色。
    float radial_squared = dot(delta_world, delta_world) / max(radius * radius, 1.0);
    // 平滑收束到边界；中心仍保留足够强光对比。
    float attenuation = pow(max(1.0 - radial_squared, 0.0), 2.0) * max(energy, 0.0);
    // 深度设正下限，避免光源恰好位于片元时 normalize(0)。
    vec3 light_direction = normalize(vec3(delta_world.x, -delta_world.y, max(depth, 1.0)));
    // 真实法线控制受光面；不对背面使用绝对值。
    float diffuse = max(dot(surface_normal, light_direction), 0.0);
    // 观察方向固定朝镜头，符合统一正交烘焙。
    vec3 half_direction = normalize(light_direction + vec3(0.0, 0.0, 1.0));
    // 粗糙玻璃形成宽而弱的高光，平滑玻璃形成较窄高光。
    float exponent = mix(96.0, 8.0, roughness * roughness);
    // 可独立关闭高光；漫反射为零时也不产生背面高光。
    float specular = specular_enabled ? pow(max(dot(surface_normal, half_direction), 0.0), exponent)
        * (1.0 - roughness) * specular_gain * diffuse : 0.0;
    return light_color * attenuation * (albedo * diffuse * diffuse_gain + vec3(specular));
}

// 只传递世界位置和纯调色，不覆盖引擎原有的顶点变换。
void vertex() {
    world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
    vertex_tint = COLOR;
    world_width_per_uv = length(MODEL_MATRIX[0].xy) * float(textureSize(base_texture, 0).x);
}

// coordinates为同一模型各通道共享的UV；返回未乘节点调色的直通alpha颜色。
vec4 shade_model(vec2 coordinates) {
    // base保留烘焙的弱明暗与材质细节。
    vec4 base = texture(base_texture, coordinates);
    // 同一UV获取线性粗糙度、两类灯具和实体边缘。
    vec4 mask = texture(material_mask, coordinates);
    // 平面法线是关闭法线时的明确回退。
    vec3 surface_normal = vec3(0.0, 0.0, 1.0);
    if (normal_enabled) {
        // 解码的是摄影机空间法线；不交给Godot再次翻Y。
        vec3 decoded = texture(normal_texture, coordinates).rgb * 2.0 - 1.0;
        decoded.xy *= normal_axis_sign;
        surface_normal = decoded / max(length(decoded), 0.0001);
    }
    // 避免离散蒙版把高光指数推到极端；0.08仍允许明确的玻璃亮点。
    float roughness = clamp(mask.r, 0.08, 1.0);
    // 基础照明克制，强光只由下方两个局部项增加。
    vec3 lit = base.rgb * environment_tint.rgb * ambient_strength;
    // 空贴图默认为黑；响应来自真实Spot对几何表面的漫反射烘焙，不复制光晕或镜面。
    vec2 lighting = texture(lighting_texture, coordinates).rg;
    lit += (warm_emission_color.rgb * lighting.r + cool_emission_color.rgb * lighting.g) * light_map_strength;
    if (local_lights_enabled) {
        lit += local_illumination(base.rgb, surface_normal, roughness, light_a_position,
            light_a_color.rgb, light_a_radius, light_a_depth, light_a_energy);
        lit += local_illumination(base.rgb, surface_normal, roughness, light_b_position,
            light_b_color.rgb, light_b_radius, light_b_depth, light_b_energy);
    }
    if (emission_enabled) {
        if (use_emission_color_texture) {
            // 保留独立模型灯罩的真实RGB；最终实体alpha统一在下方处理，避免灯缘覆盖率被平方。
            vec4 emitted = texture(emission_color_texture, coordinates);
            lit += emitted.rgb * emission_strength;
        } else {
            lit += (warm_emission_color.rgb * mask.g + cool_emission_color.rgb * mask.b) * emission_strength;
        }
    }
    lit = mix(lit, atmosphere_color.rgb, atmosphere_amount);
    // 两张通道拥有同一覆盖边缘，取min而非相乘，避免alpha被平方后产生暗边。
    float alpha = min(base.a, mask.a);
    return vec4(lit, alpha);
}

// 主楼单次着色，只有极近檐角开启轻微三点快门；按预乘覆盖率混合，避免透明边缘黑边。
void fragment() {
    // 中心采样是默认路径，主楼不增加偏移采样。
    vec4 shaded = shade_model(UV);
    if (shutter_world_pixels > 0.0) {
        // 两端各偏移半个快门宽度；4世界像素全宽对应左右各2世界像素。
        vec2 offset = vec2(shutter_world_pixels * 0.5 / max(world_width_per_uv, 1.0), 0.0);
        // 两侧采样仍使用同一模型的全部通道，灯罩与法线不会错位。
        vec4 left = shade_model(UV - offset);
        // 第三个曝光点不新建Sprite或独立画布。
        vec4 right = shade_model(UV + offset);
        // 先混合覆盖率，再反预乘；透明像素中的RGB不会污染实体边缘。
        float coverage = shaded.a * 0.50 + left.a * 0.25 + right.a * 0.25;
        // 三次曝光使用固定且总和为1的权重。
        vec3 premultiplied = shaded.rgb * shaded.a * 0.50 + left.rgb * left.a * 0.25 + right.rgb * right.a * 0.25;
        shaded = vec4(premultiplied / max(coverage, 0.0001), coverage);
    }
    COLOR = vec4(shaded.rgb * vertex_tint.rgb, shaded.a * vertex_tint.a);
}
