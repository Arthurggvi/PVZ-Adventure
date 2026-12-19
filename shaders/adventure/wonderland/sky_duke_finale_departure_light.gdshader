// 临终裂缝只亮一次。光沿甲板扫开，薄尘随后落低并露出原画。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// 复用原磁暴云纹，在两个尺度上采样余尘。
uniform sampler2D cloud_grain : repeat_enable, filter_linear;
// 角色最后一道传送裂缝在可见画幅中的位置。
uniform vec2 seam_uv = vec2(0.92, 0.49);
// 原画完全消隐后的秒数。
uniform float age = 0.0;

// 用预乘透明度叠光。输出随局部光照与烟密度一起衰减。
vec4 over(vec4 base, vec3 hue, float opacity) {
	return vec4(hue * opacity, opacity) + base * (1.0 - opacity);
}

// 在缓慢沉降的卷尘中保留少量被裂光照到的碎屑。
float ash_points(vec2 uv, float seconds) {
	vec2 swept = uv * vec2(85.0, 49.0) + vec2(17.0 * seconds, -11.0 * seconds * seconds); // 尘粒一起被气流拖曳下来。
	vec2 cell = floor(swept); // 每个网格至多留一颗碎屑。
	float salt = fract(sin(dot(cell, vec2(23.438, 51.149))) * 6373.240); // 静态随机种子，避免每帧乱闪。
	vec2 center = vec2(0.17 + 0.66 * fract(salt * 48.33), 0.18 + 0.64 * fract(salt * 81.71)); // 打散格点感。
	float mark = 1.0 - smoothstep(0.042, 0.137, length(fract(swept) - center)); // 软边碎屑只占几像素。
	return step(0.964, salt) * mark;
}

void fragment() {
	vec2 point = UV - seam_uv; // 磁暴原画裂缝的相对坐标。
	float distance_to_seam = length(point * vec2(1.0, 1.64)); // 令冲击沿甲板方向伸展。
	float run = 1.0 - pow(1.0 - smoothstep(-0.025, 0.182, age), 1.65); // 冲击前沿破开后迅速越过场地。
	float radius = mix(0.018, 1.22, run); // 当帧扩散半径。
	float depth = radius - distance_to_seam; // 进入裂光扫过的空气后逐步变浅。
	float flash = 1.0 - smoothstep(0.025, 0.216, age); // 单次曝光的衰减。
	float dust_flow = smoothstep(0.09, 0.94, age); // 尘带逐渐沿甲板沉降。
	float cloud = texture(cloud_grain, UV * vec2(3.45, 4.35) + vec2(age * 0.72, -dust_flow * 0.39)).r; // 大面积软边尘带。
	float wisps = texture(cloud_grain, UV * vec2(8.55, 12.2) + vec2(age * 1.38, -dust_flow * 0.85)).r; // 尘带边缘较小的卷纹。

	float seam_height = 1.0 - smoothstep(0.055, 0.30, abs(point.y + 0.03)); // 裂缝到两端自然收尖。
	float torn_edge = 0.004 * sin(point.y * 51.0) + 0.005 * (wisps - 0.5); // 留下细小的错断。
	float split_range = abs(point.x - torn_edge); // 当前像素到实际破口的横向距离。
	float split_time = 1.0 - smoothstep(0.031, 0.105, age); // 核心比横向余波更早合拢。
	float split = exp(-split_range * 485.0) * seam_height * split_time; // 亮白收在裂缝细芯。
	float spill = exp(-split_range * 51.0) * seam_height * split_time; // 裂缝附近有较暖的漫光。
	float lead = exp(-abs(depth + 0.024 * (cloud - 0.5)) / mix(0.013, 0.044, run)); // 压住宽度，保留空气前沿的形状。
	float wake = smoothstep(-0.035, 0.16, depth) * (0.74 + 0.26 * cloud); // 已被扫亮的甲板和云。
	float exposure = flash * (0.09 + 0.21 * wake + 0.40 * lead); // 全场曝光很短，最亮处跟着前沿过场。

	float deck_line = mix(0.085, 0.229, dust_flow) + 0.062 * point.x + 0.038 * (cloud - 0.5); // 尘雾沿甲板下沉，边缘随风起伏。
	float height = (point.y - deck_line) / mix(0.095, 0.076, dust_flow); // 到这帧尘带中心的相对高度。
	float density = exp(-height * height) * smoothstep(0.28, 0.75, cloud * 0.70 + wisps * 0.30); // 沉降中的非均匀雾密度。
	float settling = smoothstep(0.045, 0.19, age) * (1.0 - smoothstep(0.34, 1.05, age)); // 余尘缓起慢落。
	float shade = (1.0 - smoothstep(0.22, 0.76, age)) * smoothstep(0.075, 0.23, age); // 闪光回落时压住远处反亮。
	vec3 dust = mix(vec3(0.36, 0.34, 0.35), vec3(0.84, 0.74, 0.57), 0.21 + 0.66 * cloud); // 灰尘仅厚处偏暖。
	vec3 pearly = mix(vec3(0.82, 0.87, 0.89), vec3(0.99, 0.90, 0.76), 0.38 * wake + 0.49 * lead); // 冷色空气和暖色破口自然接续。
	float ash = ash_points(UV, age) * density * settling; // 碎屑密度跟随逐渐沉下的尘团。

	vec4 light = over(vec4(0.0), vec3(0.20, 0.22, 0.26), shade * (0.105 + 0.075 * density)); // 先压住余震照度，再叠加局部散射。
	light = over(light, dust, density * settling * 0.49);
	light = over(light, vec3(0.87, 0.78, 0.62), ash * 0.43);
	light = over(light, pearly, exposure);
	light = over(light, vec3(1.0, 0.69, 0.47), spill * 0.55);
	COLOR = over(light, vec3(1.0, 0.96, 0.85), split * 0.93);
}
