// 都市人生。三种取景共用原画坐标，只让故事里实际运动的细节发生变化。
shader_type canvas_item;
render_mode unshaded;

// 场景编号由人物立绘的取景表提供，与图册翻页顺序无关。
uniform int moment = 0;
// 泡泡近景和柯洛的横幅各自有独立的动作锚点。
uniform bool wide = false;
// 正规化原画上的取景区域，纵向超出的部分留给角色卡顶部与底部。
uniform vec4 window_uv = vec4(0.0, 0.0, 1.0, 1.0);
// 卡片和研究所画框的设计尺寸，图册取零以去除裁角。
uniform vec2 frame_size = vec2(0.0);
// 转场透明度与展台过渡继续由外部控件管理。
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

// 远近镜头各自沿真实的手绘弧线追光，杯口的波纹与透视匹配。
float tea(vec2 p, bool landscape, float t) {
	vec2 lip = landscape ? vec2(886.0, 543.0) : vec2(687.0, 816.0); // 壶嘴下沿。
	vec2 surface = landscape ? vec2(924.0, 599.0) : vec2(745.0, 902.0); // 杯内落点。
	float u = clamp((p.y - lip.y) / (surface.y - lip.y), 0.0, 1.0); // 自壶嘴至杯心的垂直比例。
	float bend = landscape ? 0.82 : 1.0; // 两个机位下的弧度分别沿壶嘴、半空和入杯三处取样。
	float x = mix(lip.x, surface.x, u + bend * u * (1.0 - u)); // 随重力逐渐竖直。
	float run = (1.0 - smoothstep(0.0, landscape ? 3.6 : 4.7, abs(p.x - x))) * sin(u * 3.14159); // 分布在茶流内部。
	float glint = pow(max(0.0, cos(20.0 * u - 13.0 * t)), 3.0); // 流动的琥珀色亮纹。
	float wave = fract(t * 1.4); // 由落点向外扩散。
	float d = length((p - surface) * vec2(1.0, 1.42)); // 水面透视。
	float ring = 1.0 - smoothstep(0.4, 2.7, abs(d - (landscape ? 33.0 : 48.0) * wave)); // 水纹。
	return run * glint + ring * sin(wave * 3.14159) * 0.64;
}

// 头盔右沿的一滴水聚起后脱离帽檐。水滴走过走廊空处，避开脸和手机。
float raindrop(vec2 p, float t) {
	float beat = fract(t / 4.7); // 两次滴落间留有静止时间。
	float fall = max(0.0, (beat - 0.81) / 0.19); // 脱落后垂直加速。
	vec2 point = vec2(1058.0 + fall * 58.0, 357.0 + fall * fall * 343.0); // 雨珠中心。
	float d = length((p - point) * vec2(1.0, 0.80 - 0.42 * fall)); // 下落时拉长一点。
	return (1.0 - smoothstep(0.5, 4.0, d)) * smoothstep(0.57, 0.84, beat) * (1.0 - smoothstep(0.28, 0.70, fall));
}

// 按整景暗部、面部和光源三组取样校准。前三项为显示空间的亮度修正（8 位），末项控制色度。
// 竖版是另一个机位，沿用目标色调并补偿不同的入射光。
vec4 exposure(int scene, bool horizontal) {
	if (scene == 0) {
		return horizontal ? vec4(-5.0, -1.0, -6.0, 0.88) : vec4(-15.0, -9.0, -8.0, 0.88);
	}
	if (scene == 1) {
		return horizontal ? vec4(0.0, 25.0, 5.0, 1.16) : vec4(4.0, 23.0, 4.0, 1.04);
	}
	if (scene == 2) return vec4(-3.0, 1.0, 12.0, 0.94);
	if (scene == 3) return vec4(6.0, -2.0, -6.0, 0.88);
	return vec4(-29.0, 5.0, -13.0, 1.13);
}

// 背包、研究所与全屏图册共用同一显色曲线，只处理场景画层，不改变文字、等级和技能图标。
vec3 print_color(vec3 rgb) {
	vec4 grade = exposure(moment, wide); // 当前机位的校正值。
	float y = dot(rgb, vec3(0.2126, 0.7152, 0.0722)); // 显示亮度与色度分开调整。
	float shadow = 1.0 - smoothstep(0.18, 0.64, y); // 暗场景仍保留环境底光。
	float light = smoothstep(0.64, 0.91, y); // 主要作用于日光与反光面。
	float lift = mix(mix(grade.y, grade.x, shadow), grade.z, light); // 平滑衔接三组校准。
	float tone = clamp(y + lift / 255.0 * smoothstep(0.0, 0.18, y), 0.0, 1.0); // 保护深色线稿。
	vec3 chroma = (rgb - y) * grade.w; // 保留每张的环境色与主光方向。
	chroma += vec3(-0.008, -0.001, 0.012) * shadow + vec3(0.010, 0.002, -0.012) * light;
	// 在接近色域边界时一起压低三个通道的色度，防止发光处截成纯红或纯白。
	float peak = max(0.001, max(chroma.r, max(chroma.g, chroma.b))); // 高光余量。
	float trough = max(0.001, -min(chroma.r, min(chroma.g, chroma.b))); // 阴影余量。
	return vec3(tone) + chroma * min(1.0, min((1.0 - tone) / peak, tone / trough));
}

void fragment() {
	vec2 uv = window_uv.xy + UV * window_uv.zw; // 从画框回到原画。
	vec2 p = uv / TEXTURE_PIXEL_SIZE; // 原画像素。
	vec3 ink = print_color(texture(TEXTURE, uv, -0.35).rgb); // 缩小后仍保留眼线和轮廓。
	float t = TIME; // 待机节奏不与战斗共用计时器。
	if (moment == 0) {
		ink += vec3(0.36, 0.26, 0.11) * tea(p, wide, t);
	} else if (moment == 1) {
		// 柯洛钟面眼上的秒针逐格走动，每次跳动后平稳落位。
		vec2 d = p - (wide ? vec2(823.0, 359.0) : vec2(747.0, 454.0)); // 钟眼中心。
		float tick = floor(t) + smoothstep(0.0, 0.13, fract(t)); // 当前秒刻度。
		float angle = tick * 0.10471976; // 一秒六度。
		vec2 axis = vec2(sin(angle), -cos(angle)); // 指针方向。
		float dist = length(d - axis * clamp(dot(d, axis), 3.0, wide ? 28.0 : 37.0)); // 细针范围。
		ink = mix(ink, vec3(0.46, 0.14, 0.075), 0.82 * (1.0 - smoothstep(0.38, 1.68, dist)));
	} else if (moment == 2) {
		ink += vec3(0.48, 0.41, 0.35) * raindrop(p, t);
	} else if (moment == 3) {
		// 指挥棒慢慢脉动，同侧的帽檐与衣袖接到一点红色反光。
		vec2 wand = vec2(93.0, 310.0); // 灯管上端至下端。
		vec2 local = p - vec2(523.0, 99.0); // 灯管上端为原点。
		float u = clamp(dot(wand, local) / dot(wand, wand), 0.0, 1.0); // 沿灯管的距离比例。
		float r = length(local - wand * u); // 到灯管中心线的距离。
		float pulse = 0.5 + 0.5 * sin(t * 3.2); // 白手套与脸部保留固有色。
		ink += vec3(0.17, 0.06, 0.04) * pulse * exp(-0.012 * r);
		ink += vec3(0.09, 0.15, 0.1) * pulse * (1.0 - smoothstep(20.0, 35.0, r)) * sin(3.14159 * u);
	} else {
		// 窗纱掠过画布，背景亮部不动，只有一层柔和的天光沿着封蜡滑过。
		float wash = exp(-abs(p.x + 0.36 * p.y - 476.0 - 105.0 * sin(t * 0.95)) * 0.011); // 窗光宽度。
		ink += vec3(0.044, 0.039, 0.027) * wash * smoothstep(0.23, 0.56, ink.r);
	}
	float alpha = 1.0; // 全屏保持四角完整。
	if (frame_size.x > 0.0) {
		float radius = 13.0; // 适配背包内框与研究所铜边。
		vec2 edge = abs(UV - 0.5) * frame_size - frame_size * 0.5 + radius; // 到内圆角的位移。
		alpha = 1.0 - smoothstep(radius - 1.0, radius, length(max(edge, vec2(0.0))));
	}
	if (window_uv.w > 1.0) {
		// 背包读数区与研究所名牌底色只取同幅原画的低频色，避免文字压住五官、鞋子和道具。
		vec3 tone = print_color(textureLod(TEXTURE, vec2(uv.x, clamp(uv.y, 0.07, 0.93)), 7.0).rgb); // 周边环境色。
		float inset = min(uv.y, 1.0 - uv.y); // 到画面上下边界的距离。
		if (window_uv.x < 0.0) {
			inset = min(inset, min(uv.x, 1.0 - uv.x)); // 触屏的技能图更大，窄幅原画保留左右留边。
		}
		vec3 panel = vec3(0.048, 0.054, 0.07) + tone * 0.29; // 低反差底色。
		ink = mix(panel, ink, smoothstep(0.0, 0.019, inset));
	}
	COLOR = vec4(ink, alpha) * tint;
}
