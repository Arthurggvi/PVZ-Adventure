shader_type canvas_item;
render_mode unshaded;

// 受战斗暂停控制的流动时间。
uniform float elapsed = 0.0;
// 0 为清冷的蓝白色，1 为二阶段更明亮的蓝紫色。
uniform float phase = 0.0;

// 每格固定的偏移，避免亮灰随画面刷新闪动。
float hash_cell(vec2 cell) {
	vec3 seed = fract(vec3(cell.xyx) * 0.1031); // 交错横纵坐标作为种子。
	seed += dot(seed, seed.yzx + 33.33);
	return fract((seed.x + seed.y) * seed.z);
}

// 连续水纹噪声，冷焰升起时仍保留透亮的缝隙。
float current_field(vec2 point) {
	vec2 cell = floor(point); // 当前流场格。
	vec2 blend = smoothstep(vec2(0.0), vec2(1.0), fract(point)); // 格内平滑混合权重。
	return mix(mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), blend.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + vec2(1.0, 1.0)), blend.x), blend.y);
}

// 距离越小越接近光带中心，外缘在给定厚度内衰减。
float filament(float distance_to_center, float width) {
	return 1.0 - smoothstep(width * 0.18, width, abs(distance_to_center));
}

void fragment() {
	float x = UV.x * 308.0 - 148.0; // 相对本体脚点的横坐标，单位局部像素。
	float h = 166.0 - UV.y * 218.0; // 脚下留出余量画反光，上方留给气流。
	float breath = 0.86 + 0.14 * sin(elapsed * 2.35); // 冷光起伏缓慢，和施法聚光灯的爆发区分开。
	float current = current_field(vec2(x * 0.035 + elapsed * 0.84, h * 0.050 - elapsed * 0.61)); // 湿地和薄焰都经过同一股风。
	float breakup = current_field(vec2(x * 0.052 - current * 1.8, h * 0.029 - elapsed * 1.03)); // 只在窄边留下亮芯。

	// 脚下是断开的水光，每一圈拉开后融回积水。
	vec2 ground = vec2((x + 4.5) / (102.0 + 18.0 * phase), (h + 8.0) / (27.0 + 4.0 * phase)); // 斜视战场中的湿地投影。
	float wet_distance = length(ground + vec2((current - 0.50) * 0.08, 0.0)); // 湿地在横风里轻微变形。
	float wet_mask = 1.0 - smoothstep(0.58, 1.08, wet_distance); // 反光收在本体附近。
	float ripple_phase = fract(wet_distance * 1.82 - elapsed * 0.71); // 波纹连续向外扩散。
	float water_crescents = filament(ripple_phase - 0.30, 0.135) * wet_mask
		* smoothstep(0.29, 0.66, current) * smoothstep(0.12, 0.46, wet_distance); // 破碎的亮弧分开落在地上。
	float spill = wet_mask * filament(h + 10.0 + 7.0 * sin(0.048 * x - elapsed * 2.1), 24.0)
		* smoothstep(0.29, 0.74, current); // 贴地漂浮的冷光与水中的倒影相接。
	float glint = wet_mask * filament(h + 17.0 + (current - 0.5) * 12.0, 4.4)
		* smoothstep(0.42, 0.79, breakup); // 雨雾中仍能看到朝镜头拉长的几道银色亮面。

	// 两道冷焰从衣摆外侧向上卷，轮廓随高度抻细，给身体和雨丝留出空间。
	float lift = smoothstep(-7.0, 128.0, h); // 随高度收细的火梢。
	float wave = h * 0.042 - elapsed * 3.1; // 两侧光缕不同相位的绕行节奏。
	float left = -47.0 - lift * 26.0 + sin(wave) * (11.0 + 15.0 * lift); // 左侧掠过衣摆后往外翻。
	float right = 45.0 + lift * 33.0 + sin(wave - 1.88) * (13.0 + 15.0 * lift); // 右侧向肩后打开。
	float upper = 114.0 + phase * 29.0; // 二阶段扩大轮廓，但不盖住施法聚光灯。
	float taper = smoothstep(-14.0, 17.0, h) * (1.0 - smoothstep(56.0, upper, h)); // 避免画布边缘出现硬截断。
	float ribbons = max(filament(x - left, 21.0), filament(x - right, 26.0)); // 两股略宽的薄雾包住火芯。
	float crest = max(filament(x - left - 2.5, 8.0), filament(x - right + 2.5, 9.0)); // 雨雾下依然连贯的两道亮芯。
	float vapor = ribbons * taper * (0.25 + 0.53 * breakup) * breath; // 背后持续翻卷的白焰。
	float flame = crest * taper * (0.36 + 0.64 * smoothstep(0.28, 0.74, breakup)) * (0.86 + 0.24 * phase); // 保留亮芯后再用流场做厚薄变化。

	// 从湿地升起的银色碎屑疏于雨滴，随气流斜上旋转。
	vec2 flecks_uv = vec2(x + h * 0.24 + elapsed * 16.0, h - elapsed * (32.0 + 12.0 * phase)) / vec2(21.0, 24.0); // 顺风向上取样。
	vec2 id = floor(flecks_uv); // 火屑网格编号。
	float seed = hash_cell(id); // 出现概率与格内横向偏移。
	vec2 fleck = fract(flecks_uv) - vec2(0.18 + seed * 0.64, 0.2 + 0.6 * hash_cell(id + vec2(3.0, 7.0))); // 避开格线以免突然截断。
	float sparks = filament(length(fleck * vec2(1.0, 1.9)), 0.158) * step(0.57, seed) * taper
		* (1.0 - smoothstep(54.0, 133.0, abs(x))) * (0.52 + 0.48 * breakup); // 只让少量碎光离开衣摆。

	float sheen = water_crescents * 0.82 + spill * 0.26 + glint * 0.38 + flame * 0.83 + sparks * 0.86; // 水光、火芯与亮屑的总亮度。
	vec3 shade = mix(vec3(0.075, 0.29, 0.43), vec3(0.20, 0.19, 0.44), phase); // 从雨中的青蓝过渡到狂暴的冷紫薄焰。
	vec3 glow = mix(vec3(0.69, 0.97, 1.0), vec3(0.88, 0.80, 1.0), phase); // 只有火芯和刻亮的水光接近银白。
	float alpha = clamp(vapor * 0.65 + wet_mask * 0.20 * current + sheen, 0.0, 0.86) * COLOR.a; // 接收本体传送的整体淡入和淡出。
	COLOR = vec4(mix(shade, glow, clamp(sheen * 1.90 + sparks * 0.30, 0.0, 1.0)), alpha);
}
