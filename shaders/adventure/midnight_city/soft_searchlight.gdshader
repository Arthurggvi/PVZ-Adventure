// 不日城新闻直升机：以灯头为原点、局部+Y为光轴的有限柔光体积。
// 横断面为Gaussian，长度尾部渐消；四边形只提供透明绘制范围，不形成三角形硬边。
shader_type canvas_item;
render_mode unshaded, blend_add;

/** 实际灯头到落点的世界长度；宿主只旋转和平移节点，不缩放四边形。 */
uniform float beam_length : hint_range(1.0, 1600.0, 1.0) = 420.0;
/** 灯口附近的Gaussian标准差，单位为世界像素。 */
uniform float source_sigma : hint_range(0.5, 20.0, 0.1) = 2.8;
/** 落点附近的Gaussian标准差；不是有硬边的圆锥半径。 */
uniform float target_sigma : hint_range(4.0, 120.0, 0.5) = 38.0;
/** 空气中的中心散射密度；保持较低透明度，不把台面覆盖成一堵墙。 */
uniform float volume_density : hint_range(0.0, 0.3, 0.005) = 0.085;
/** 与场景局部灯一致的亮度倍率。 */
uniform float intensity : hint_range(0.0, 2.0, 0.01) = 1.0;
/** 局部光束和灯芯共用的冷白色。 */
uniform vec4 light_color : source_color = vec4(0.83, 0.91, 1.0, 1.0);
/** 从光轴总长的这一比例开始消散，提前融入椭圆落光。 */
uniform float tail_start : hint_range(0.1, 0.95, 0.01) = 0.68;
/** 光轴总长的这一比例处完全透明；绘制四边形应继续留出余量。 */
uniform float tail_end : hint_range(1.0, 1.2, 0.01) = 1.04;

// 灯头局部坐标，X为横断面、Y沿光轴；不使用屏幕坐标。
varying vec2 beam_coordinate;
// 纯节点调色，允许宿主保留完整透明度控制。
varying vec4 vertex_tint;

// 保留引擎原生顶点变换，只传递局部光轴坐标。
void vertex() {
    beam_coordinate = VERTEX;
    vertex_tint = COLOR;
}

// 光强连续趋零，尾部没有任何实心横截面或斜切边。
void fragment() {
    // 实际光轴长度有正下限，避免灯头和落点重合时除零。
    float length_safe = max(beam_length, 1.0);
    // 仅用于锥度和距离衰减的归一化位置。
    float progress = clamp(beam_coordinate.y / length_safe, 0.0, 1.0);
    // Gaussian宽度随距离扩大；远端保持局部窄光束。
    float sigma = max(mix(source_sigma, target_sigma, progress), 0.5);
    // 4.5倍标准差之外已近乎透明，四边形边界不会显形。
    float cross_section = exp(-0.5 * pow(beam_coordinate.x / sigma, 2.0));
    // 灯口附近平滑出现，尾部在到达落点前已经逐渐消失。
    float longitudinal = smoothstep(-4.0, 10.0, beam_coordinate.y)
        * (1.0 - smoothstep(length_safe * tail_start,
            length_safe * max(tail_end, tail_start + 0.01), beam_coordinate.y));
    // 稀薄体积光在远处减弱；落地亮度交给单独椭圆光斑。
    float attenuation = mix(1.0, 0.48, progress);
    // 加法混合只增加有限冷白散射，不改变基础实体alpha。
    float alpha = cross_section * longitudinal * attenuation * volume_density
        * intensity * light_color.a * vertex_tint.a;
    COLOR = vec4(light_color.rgb * vertex_tint.rgb, alpha);
}
