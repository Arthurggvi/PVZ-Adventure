// 雨中舞的雨柱、斜向天光与地表水纹。整层只写颜色，所用时间随战斗暂停。
shader_type canvas_item;
render_mode unshaded;

// 已开始加速的游戏秒。
uniform float seconds = 0.0;
// 降雨主体的入场和离场透明度。
uniform float strength : hint_range(0.0, 1.0) = 0.0;
// 结束前从低处往外卷起的退雨相位。
uniform float retreat : hint_range(0.0, 1.0) = 0.0;
// 开启装饰渲染时增加近镜头的大雨滴和副水纹。
uniform bool fine_rain = true;

// 返回格点间彼此无关的落雨种子；先打散位置再用同一散列得到色阶。
float rain_hash(vec2 cell) {
	vec3 seed = fract(vec3(cell.xyx) * 0.1031); // 小数范围内的种子混合，避免三角函数散列的跨设备误差。
	seed += dot(seed, seed.yzx + 33.33);
	return fract((seed.x + seed.y) * seed.z);
}

// 以半宽 width 塑造灯柱雾边，delta 是离灯柱中心的有符号距离。
float mist_band(float delta, float width) {
	float normalized = delta / width; // 该颜色层在宽度之外迅速淡出。
	return exp(-normalized * normalized);
}

// 横向坐标沿降雨方向剪切，每层具有自己的滴径、密度、速度与长度。
float rain_sheet(vec2 p, float slant, vec2 grid, float fall, float width, float sparsity) {
	vec2 track = vec2(p.x - slant * p.y, p.y) * grid - vec2(0.0, seconds * fall); // 向右下坠落的轨道。
	vec2 offset = fract(track); // 水滴在单元格里的当前位置。
	float seed = rain_hash(floor(track)); // 同一滴雨的亮度和头尾偏移保持一致。
	float lateral = abs(offset.x - mix(0.16, 0.84, seed)); // 雨滴很窄，以横向距离生成高光和柔边。
	float stroke = 1.0 - smoothstep(width * 0.25, width, lateral); // 稍宽的雨滴外轮廓。
	float head = mix(0.63, 0.92, fract(seed * 7.13)); // 各滴长度错开，尾部更透明。
	float lengthwise = smoothstep(0.08, head, offset.y) * (1.0 - smoothstep(head, head + 0.055, offset.y)); // 雨滴下端最亮。
	return stroke * lengthwise * smoothstep(sparsity, 0.96, seed);
}

// 在地面压扁的同心波，种子控制相位和细波扭曲。
float puddle(vec2 p, vec2 center, float seed) {
	vec2 foreshortened = (p - center) * vec2(1.0, 2.8); // 对应棋盘的俯视透视，横向距离保留原比例。
	float cycle = fract(seed + seconds * (0.86 + seed * 0.18)); // 触地点按自己的连续周期散开。
	float radius = length(foreshortened) + 0.004 * sin(foreshortened.x * 86.0 + foreshortened.y * 64.0); // 风使水纹略有褶皱。
	float travel = 0.017 + cycle * 0.118; // 水纹从中心扩散到有限半径。
	float front = 1.0 - smoothstep(0.0008, 0.0036, abs(radius - travel)); // 外缘更清晰。
	float return_wave = 1.0 - smoothstep(0.0005, 0.0028, abs(radius - travel * 0.70)); // 内侧反射波更细。
	return (front + 0.47 * return_wave) * sin(cycle * 3.14159) * (0.54 + 0.46 * smoothstep(-0.12, 0.08, foreshortened.x));
}

void fragment() {
	vec2 p = UV; // 与实际画布安全区域一起伸展的归一化坐标。
	float sloping = p.x - 0.33 * p.y; // 主雨帘和天光来自同一风向。
	float right = p.x + 0.25 * p.y; // 较冷的远侧光柱逆向切开雨帘。
	float head = mix(1.28, -0.38, smoothstep(0.0, 0.85, seconds)); // 起手雨沿右上方横扫入场。
	float entry = smoothstep(head - 0.12, head + 0.25, right); // 前檐经过后才出现完整雨幕。
	float wind = 0.014 * sin(seconds * 1.8 + p.y * 8.0); // 风摆只用于光帘，不推动棋盘对象。
	float curtain = 0.65 * mist_band(sloping - 0.07 - wind, 0.13); // 左右两条雨柱是主要的远景剪影。
	curtain += 0.60 * mist_band(right - 0.99 + wind * 0.7, 0.15);
	float broad = mist_band(sloping - 0.51 + wind, 0.065); // 中央开口旁的窄天光。
	float ribs = 0.38 + 0.62 * pow(0.5 + 0.5 * sin(sloping * 109.0 + 0.6 * sin(p.y * 5.2 - seconds)), 5.0); // 把宽帘分成连贯而不均匀的垂丝。
	float shaft = (0.79 * curtain + 0.24 * broad) * ribs * (1.0 - 0.63 * p.y); // 背光随着落雨高度逐级变弱。
	float window = smoothstep(0.11, 0.28, p.y); // 让顶栏保持清楚，完整雨帘在棋盘上展开。
	float retreating = 1.0 - retreat * smoothstep(0.20, 0.94, p.y) * (0.64 + 0.36 * sin(p.x * 6.2)); // 雨脚先向两侧散掉，再收上方光。
	float distant = rain_sheet(p, 0.24, vec2(167.0, 9.5), 5.4, 0.115, 0.34) * (0.28 + 0.67 * curtain); // 密而细的背景雨。
	float middle = rain_sheet(p + vec2(0.028, 0.21), 0.33, vec2(91.0, 7.0), 6.6, 0.102, 0.42) * (0.36 + 0.59 * shaft); // 在光里清晰的中层雨。
	float close_rain = 0.0; // 低渲染档省去穿过侧翼的近处大雨滴。
	float ground = puddle(p, vec2(0.30, 0.83), 0.11) + puddle(p, vec2(0.76, 0.84), 0.82); // 前排积水的两个主要落点。
	if (fine_rain) {
		close_rain = rain_sheet(p + vec2(-0.038, 0.04), 0.41, vec2(54.0, 4.5), 6.6, 0.09, 0.59) * (0.12 + 0.70 * curtain);
		ground += 0.72 * puddle(p, vec2(0.54, 0.72), 0.52) + 0.65 * puddle(p, vec2(0.89, 0.68), 0.31);
	}
	float reflective = mist_band(p.y - 0.81, 0.11) * (0.25 + 0.75 * curtain); // 水纹弯线落在下方地面而非贴住整屏。
	float fold = p.y * 108.0 + sin(p.x * 39.0 + seconds * 0.87) * 2.1 + sin(p.x * 15.0 - seconds * 1.18) * 2.6; // 两组水波叠成不规则的细微折光。
	float caustic = pow(0.5 + 0.5 * sin(fold), 15.0) * (0.3 + 0.7 * sin(p.x * 18.0 + p.y * 13.0) * sin(p.x * 18.0 + p.y * 13.0)); // 只有波峰交接处亮起。
	float bow = mist_band(right - head, 0.052) * (1.0 - smoothstep(0.43, 0.90, seconds)); // 起手只有一条明亮的雨前沿。
	float shade = window * (0.090 + 0.17 * curtain + 0.035 * reflective) + 0.070 * curtain; // 深处的雨云使场景偏蓝紫。
	float mist = (shaft * 0.26 + bow * 0.21 + reflective * (0.10 + caustic * 0.17)) * window; // 中低位的冷光与沿地面的反照。
	float shimmer = window * (distant * 0.34 + middle * 0.54 + close_rain * 0.58 + ground * 0.39); // 薄高光仅出现在雨点和水波的笔触上。
	vec3 dusk = mix(vec3(0.14, 0.12, 0.32), vec3(0.17, 0.33, 0.50), smoothstep(0.23, 0.85, p.x)); // 两侧雨柱有紫、青之分。
	vec3 radiance = mix(vec3(0.43, 0.61, 0.95), vec3(0.70, 0.91, 1.0), smoothstep(0.40, 0.92, p.x)); // 空气中的两种雨光。
	float weight = max(shade + mist + shimmer, 0.0001); // 将三层颜色合并为一次常规 alpha 混合。
	vec3 tint = (dusk * shade + radiance * mist + vec3(0.83, 0.95, 1.0) * shimmer) / weight; // 明亮雨丝覆盖在雾光和阴雨蓝之上。
	COLOR = vec4(tint, min(0.64, weight) * window * strength * entry * retreating);
}
