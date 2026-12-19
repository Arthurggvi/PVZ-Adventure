shader_type canvas_item;
render_mode unshaded;

// 本局有效战斗秒数。暂停时所有横风、灰屑和冲击纹保持原状。
uniform float elapsed = 0.0;
// 风幕向种植区压入的比例。
uniform float pressure = 0.0;
// 每次关键读秒的瞬时冲击强度，从 1 回落到 0。
uniform float strike = 0.0;
// 登场后经过的战斗秒数，准备期为 -1。
uniform float arrival = -1.0;

// 用屏幕网格稳定取样，不逐帧生成粒子。
float hash_cell(vec2 cell) {
	vec3 seed = fract(vec3(cell.xyx) * 0.1031); // 轴向交错的低成本种子。
	seed += dot(seed, seed.yzx + 33.33);
	return fract((seed.x + seed.y) * seed.z);
}

// 让两条相邻气流平滑过渡，留出体积感。
float noise_field(vec2 point) {
	vec2 cell = floor(point); // 当前风场格子。
	vec2 blend = smoothstep(vec2(0.0), vec2(1.0), fract(point)); // 格内连续权重。
	return mix(mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), blend.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + vec2(1.0)), blend.x), blend.y);
}

void fragment() {
	vec2 uv = UV; // 只绘制界面覆盖层，无需采样或复制战场颜色。
	float tilt = uv.x + 0.30 * (uv.y - 0.5); // 风头从右侧斜切入画面。
	float edge_dist = min(uv.y, 1.0 - uv.y); // 植物可见区域与上下框线的距离。
	float drive = 0.42 + 0.94 * pressure; // 红沙随倒计时逐步加速。
	float shear = noise_field(vec2(tilt * 5.8 + elapsed * drive, uv.y * 10.0 - elapsed * 0.39)); // 翻卷暗部。
	float grit = noise_field(vec2(tilt * 12.0 + elapsed * (drive + 1.5), uv.y * 49.0 + shear * 3.8)); // 横向扯开的细长沙纹。
	float lip = 1.04 - pressure * 0.43 + (shear - 0.5) * 0.09; // 右缘沙墙随紧迫程度推进。
	float front = smoothstep(lip - 0.20, lip + 0.09, tilt); // 让外缘烟幕后方更暗，正中央仍能种植。
	float rim = 1.0 - smoothstep(0.0, 0.17 + pressure * 0.07, edge_dist); // 上下边缘同时往内收。
	float dark = pressure * (0.43 * front + 0.39 * rim) * (0.62 + 0.38 * shear); // 半透明焦红暗幕。
	float wake = pressure * front * smoothstep(0.53, 0.86, grit) * (0.29 + 0.49 * rim); // 穿过暗幕的红色砂纹。

	// 每个最后读秒拉过一束破碎的弧线，登场时冲击从右侧横扫。
	float travel = arrival >= 0.0 ? clamp(arrival * 3.3, 0.0, 1.0) : 1.0 - pow(strike, 0.40); // 已扫过的视口比例。
	float arc = 1.14 - travel * 1.47 + 0.43 * pow(abs(uv.y - 0.52), 1.55); // 冲击前沿在上下边缘略滞后。
	float arc_gap = abs(tilt - arc + (grit - 0.5) * 0.028); // 颗粒将冲击纹切成不同厚度。
	float flare = (1.0 - smoothstep(0.015, 0.093, arc_gap)) * strike; // 短促的暖红刃光。
	flare *= (0.22 + rim * 0.83 + front * 0.55) * (0.42 + 0.58 * grit);

	// 稀疏高亮灰屑最快，其余层保持深色，让最终读秒依然清楚。
	vec2 spark_uv = vec2((tilt + elapsed * (0.62 + drive)) * 23.0, (uv.y - elapsed * 0.075) * 42.0); // 细长轨迹的统一采样网格。
	vec2 spark_id = floor(spark_uv); // 每个格子最多一枚火屑。
	float spark_seed = hash_cell(spark_id); // 决定位置及出现密度。
	vec2 spark = fract(spark_uv) - vec2(0.2 + 0.6 * spark_seed, 0.24 + 0.52 * hash_cell(spark_id + vec2(5.0, 3.0))); // 格内偏移。
	float ember = (1.0 - smoothstep(0.032, 0.23, length(vec2(spark.x, spark.y * 4.3))))
		* step(0.66, spark_seed) * pressure * max(rim, front * 0.82); // 火屑集中在屏边和来袭方向。
	float light = flare * 0.70 + wake + ember * 0.77; // 暗沙、扫过的冲击和细小余烬叠合。
	vec3 shade = mix(vec3(0.035, 0.010, 0.033), vec3(0.20, 0.024, 0.032), front * 0.72 + rim * 0.23); // 边缘黑紫过渡到来袭赤红。
	vec3 glow = mix(vec3(0.75, 0.092, 0.058), vec3(1.0, 0.62, 0.22), clamp(ember * 1.6 + flare * 0.27, 0.0, 1.0)); // 只让细小热点发亮。
	COLOR = vec4(mix(shade, glow, clamp(light * 1.55, 0.0, 1.0)), clamp(dark + light, 0.0, 0.72));
}
