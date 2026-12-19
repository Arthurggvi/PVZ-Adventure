shader_type canvas_item;
render_mode unshaded, blend_add;

// 当前只绘制一张海报的效果。底图是独立节点，着色器不采样也不挪动底图像素。
uniform int motif = 0;
// 效果矩形相对海报源图的左上角与宽高，随真实裁边对齐旗帜、机群等物件。
uniform vec4 source_region = vec4(0.0, 0.0, 1.0, 1.0);

// 局部柔光，在源图坐标中指定中心和两轴范围。
float soft_area(vec2 uv, vec2 center, vec2 extent) {
	return 1.0 - smoothstep(0.10, 1.0, length((uv - center) / extent));
}

// 人物保护遮罩。整个内区完全盖住效果，外围只柔化效果的边缘。
float holdout(vec2 uv, vec2 center, vec2 extent) {
	return 1.0 - smoothstep(0.89, 1.10, length((uv - center) / extent));
}

// 在移动坐标上撒稀疏的小笔触；长度和网格比例区分火星、雨丝、尾流。
float flecks(vec2 uv, vec2 grid, vec2 travel, float width, float length_uv, float density) {
	vec2 field = uv * grid + travel; // 整组笔触沿同一风向，不随底图运动。
	vec2 id = floor(field); // 每格随机值固定，不会逐帧闪跳。
	vec3 seed = fract(vec3(id.xyx) * vec3(0.1031, 0.1137, 0.1379));
	seed += dot(seed, seed.yxz + 19.19);
	vec3 grain = fract((seed.xxy + seed.yzz) * seed.zyx);
	vec2 mark = fract(field) - mix(vec2(0.26), vec2(0.74), grain.xy); // 粒子中心留在格内。
	mark.x += mark.y * 0.29;
	return (1.0 - smoothstep(0.10, 1.0, length(mark / vec2(width, length_uv))))
		* step(1.0 - density, grain.z) * (0.44 + 0.56 * grain.y);
}

// 平面光束，从起点沿斜率展开。只由环境光层使用。
float shaft(vec2 uv, vec2 source, float slope, float spread) {
	float down = max(0.0, uv.y - source.y); // 向下逐渐扩散。
	float off_axis = abs(uv.x - source.x - slope * down);
	return (1.0 - smoothstep(0.0, 0.024 + down * spread, off_axis))
		* (1.0 - smoothstep(0.26, 0.92, down));
}

void fragment() {
	vec2 uv = source_region.xy + UV * source_region.zw; // 对齐源画而不是视口，裁切后的遮罩仍对应原来的部位。
	float a = TIME * (TAU / 12.0); // 同一时间基准，各主题按自己的节奏连续变化。
	vec3 environment = vec3(0.0); // 在人物身后的旗面、灯束、云水等光影。
	vec3 particles = vec3(0.0); // 独立平面的火花、雪、雨和碎光。
	float background_block = 0.0; // 人物或结构遮住背后的环境光。
	float foreground_block = 0.0; // 靠近人物五官及双手时抑制前景粒子。

	if (motif == 1) { // 征兵令：旗面掠过暖光，营地余烬逆风升起。
		float cloth = soft_area(uv, vec2(0.55, 0.18), vec2(0.43, 0.35));
		float fold_light = smoothstep(0.06, 1.0, sin(uv.x * 18.0 + uv.y * 12.0 - a * 3.0));
		float ember = flecks(uv, vec2(27.0, 19.0), vec2(-0.89, 0.78) * TIME, 0.12, 0.11, 0.34);
		environment = vec3(0.52, 0.14, 0.048) * cloth * (0.12 + 0.85 * fold_light);
		particles = vec3(1.0, 0.46, 0.19) * ember * soft_area(uv, vec2(0.23, 0.76), vec2(0.46, 0.48)) * 0.76;
		foreground_block = holdout(uv, vec2(0.416, 0.396), vec2(0.22, 0.27));
		background_block = max(foreground_block, holdout(uv, vec2(0.58, 0.71), vec2(0.23, 0.28)));
	} else if (motif == 2) { // 墓园演唱会：追光摇过幕布，细雨穿过舞台前景。
		float lead = shaft(uv, vec2(0.46, 0.0), -0.30 + 0.22 * sin(a * 2.0), 0.21);
		float echo = shaft(uv, vec2(0.70, 0.02), -0.14 - 0.17 * sin(a * 2.0 + 1.2), 0.12);
		float rain = flecks(uv, vec2(36.0, 20.0), vec2(1.17, -3.55) * TIME, 0.052, 0.28, 0.39);
		environment = vec3(0.79, 0.57, 1.0) * (lead * 0.24 + echo * 0.22);
		particles = vec3(0.71, 0.79, 1.0) * rain * (0.28 + 0.27 * lead);
		foreground_block = max(holdout(uv, vec2(0.377, 0.354), vec2(0.19, 0.28)),
			holdout(uv, vec2(0.688, 0.49), vec2(0.16, 0.21)));
		foreground_block = max(foreground_block, holdout(uv, vec2(0.253, 0.61), vec2(0.067, 0.108)));
		background_block = max(foreground_block, holdout(uv, vec2(0.42, 0.65), vec2(0.28, 0.24)));
	} else if (motif == 3) { // 海潮警报：浪尖的磷光前后交错，深处的灯光波动。
		float water = smoothstep(0.54, 0.78, uv.y) * (1.0 - smoothstep(0.56, 0.79, uv.x));
		float swell = sin(uv.y * 39.0 + uv.x * 12.0 - a * 3.0);
		float glint = smoothstep(0.55, 0.94, swell) * water;
		float spray = flecks(uv, vec2(23.0, 31.0), vec2(-1.92, 0.22) * TIME, 0.128, 0.14, 0.53);
		float lamp = soft_area(uv, vec2(0.244, 0.825), vec2(0.074, 0.092));
		environment = vec3(0.22, 0.55, 0.75) * glint * 0.34 + vec3(0.45, 0.24, 0.07) * lamp * (0.27 + 0.23 * sin(a * 3.0));
		particles = vec3(0.50, 0.84, 1.0) * spray * water * 0.65;
		foreground_block = holdout(uv, vec2(0.423, 0.383), vec2(0.251, 0.210));
		background_block = foreground_block;
	} else if (motif == 4) { // 雪线禁行：极光在山背后舒展，雪以斜风掠过。
		float crest = 0.18 - 0.14 * uv.x + 0.047 * sin(uv.x * 21.0 + a * 2.0);
		float aurora = (1.0 - smoothstep(0.0, 0.125, abs(uv.y - crest)))
			* soft_area(uv, vec2(0.51, 0.11), vec2(0.36, 0.26));
		float snow = flecks(uv, vec2(33.0, 23.0), vec2(-2.0, -0.56) * TIME, 0.15, 0.10, 0.67);
		environment = vec3(0.31, 0.91, 0.76) * aurora * 0.30;
		particles = vec3(0.78, 0.94, 1.0) * snow * 0.61;
		foreground_block = max(holdout(uv, vec2(0.335, 0.333), vec2(0.145, 0.24)),
			holdout(uv, vec2(0.197, 0.477), vec2(0.058, 0.107)));
		background_block = max(foreground_block, holdout(uv, vec2(0.473, 0.47), vec2(0.18, 0.23)));
	} else if (motif == 5) { // 午夜弥撒：祷告者身后的花窗和烛台，亮暗以不同相位呼吸。
		float ray = shaft(uv, vec2(0.177, 0.08), 0.11 + 0.026 * sin(a), 0.095);
		float candles = soft_area(uv, vec2(0.087, 0.853), vec2(0.060, 0.102)) * (0.55 + 0.35 * sin(a * 6.0))
			+ soft_area(uv, vec2(0.164, 0.897), vec2(0.050, 0.093)) * (0.58 + 0.38 * sin(a * 9.0 + 1.8));
		float dust = flecks(uv, vec2(31.0, 25.0), vec2(-0.16, 0.57) * TIME, 0.12, 0.10, 0.64);
		environment = vec3(1.0, 0.71, 0.39) * (candles * 0.49 + ray * (0.11 + 0.064 * sin(a * 2.0)));
		particles = vec3(1.0, 0.82, 0.56) * dust * (0.26 * ray + candles * 0.37);
		foreground_block = max(holdout(uv, vec2(0.328, 0.357), vec2(0.147, 0.23)),
			holdout(uv, vec2(0.251, 0.574), vec2(0.085, 0.116)));
		background_block = max(foreground_block, holdout(uv, vec2(0.447, 0.58), vec2(0.15, 0.24)));
	} else if (motif == 6) { // 空袭警报：低处云丝和尾迹移过云层，近景公爵保持静止。
		float sky = soft_area(uv, vec2(0.30, 0.73), vec2(0.36, 0.26));
		float trace = smoothstep(0.18, 1.0, sin(uv.y * 56.0 + uv.x * 11.0 - a * 3.0)) * sky;
		float slipstream = flecks(uv, vec2(24.0, 29.0), vec2(2.1, 0.29) * TIME, 0.26, 0.034, 0.61);
		environment = vec3(0.81, 0.59, 0.32) * trace * 0.20;
		particles = vec3(1.0, 0.83, 0.56) * slipstream * sky * 0.69;
		foreground_block = max(holdout(uv, vec2(0.401, 0.279), vec2(0.211, 0.245)),
			holdout(uv, vec2(0.130, 0.314), vec2(0.152, 0.105)));
		background_block = max(foreground_block, holdout(uv, vec2(0.483, 0.526), vec2(0.195, 0.142)));
	} else if (motif == 7) { // 熔炉开工令：紫色能量环自炉心向外，橙色火星从排口浮起。
		vec2 center = vec2(0.416, 0.52); // 距演员的脸有独立的留白。
		float core = soft_area(uv, center, vec2(0.13, 0.20));
		float fire = soft_area(uv, vec2(0.58, 0.23), vec2(0.11, 0.155))
			+ soft_area(uv, vec2(0.315, 0.204), vec2(0.12, 0.17));
		float charge = 0.5 + 0.5 * cos(a * 3.0 - length((uv - center) * 35.0));
		float spark = flecks(uv, vec2(30.0, 22.0), vec2(-0.52, 1.45) * TIME, 0.16, 0.09, 0.41);
		environment = vec3(0.75, 0.21, 1.0) * core * (0.08 + 0.34 * charge) + vec3(1.0, 0.44, 0.11) * fire * (0.16 + 0.08 * sin(a * 7.0));
		particles = vec3(1.0, 0.45, 0.24) * spark * fire * 0.78;
		foreground_block = max(holdout(uv, vec2(0.370, 0.297), vec2(0.11, 0.14)),
			holdout(uv, vec2(0.190, 0.59), vec2(0.19, 0.205)));
		background_block = foreground_block;
	} else if (motif == 8) { // 引力禁区：两条亮弧沿暗核不同步转动，人物轮廓隔开背景。
		vec2 well = uv - vec2(0.219, 0.280); // 原画左侧暗核的近似中心。
		vec2 ellipse_uv = well * vec2(1.0, 0.73); // 明暗弧的椭圆坐标。
		float radius = length(ellipse_uv);
		float rim = 1.0 - smoothstep(0.012, 0.062, abs(radius - 0.143));
		vec2 orbit = vec2(cos(a * 2.0), sin(a * 2.0)) * 0.145;
		vec2 trail = vec2(cos(1.3 - a * 3.0), sin(1.3 - a * 3.0)) * 0.141; // 内弧以自己的速度反向流动。
		float arc = soft_area(ellipse_uv, orbit, vec2(0.087, 0.061)) * rim;
		float reverse = soft_area(ellipse_uv, trail, vec2(0.052, 0.083)) * rim;
		environment = vec3(0.33, 0.68, 1.0) * (arc * 0.64 + reverse * 0.40);
		particles = vec3(0.72, 0.92, 1.0) * soft_area(ellipse_uv, orbit * 1.14, vec2(0.029, 0.019)) * rim * 0.32;
		foreground_block = max(holdout(uv, vec2(0.390, 0.231), vec2(0.113, 0.180)),
			holdout(uv, vec2(0.129, 0.395), vec2(0.080, 0.122)));
		background_block = max(foreground_block, holdout(uv, vec2(0.456, 0.51), vec2(0.14, 0.26)));
	}

	float margin = 1.0 - smoothstep(0.60, 0.78, uv.x); // 进入情报栏前自然淡去。
	vec3 paint = environment * (1.0 - background_block) + particles * (1.0 - foreground_block);
	COLOR = vec4(paint * margin, 1.0);
}
