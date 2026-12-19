shader_type canvas_item;
render_mode unshaded;

// 由本体动画节点传入的有效战斗秒数。
uniform float elapsed = 0.0;
// 二阶段过渡权重，0 为暗烟与弱余烬，1 为抬高的火云与明亮火纹。
uniform float fury = 0.0;

// 以固定网格坐标生成稳定的颗粒偏移。
float hash_cell(vec2 cell) {
	vec3 hash = fract(vec3(cell.xyx) * 0.1031); // 避免相邻坐标得到成片相同的颗粒。
	hash += dot(hash, hash.yzx + 33.33);
	return fract((hash.x + hash.y) * hash.z);
}

// 连续噪声让烟层随风翻卷，避免硬边的方格闪烁。
float noise_field(vec2 point) {
	vec2 cell = floor(point); // 所在噪声格子。
	vec2 blend = fract(point); // 格内插值权重。
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), blend.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + vec2(1.0)), blend.x), blend.y);
}

void fragment() {
	// 与局部烟焰画布同宽高，脚点下方保留一小段空间绘制地面余火。
	float x = UV.x * 356.0 - 170.0; // 相对本体左右的像素。
	float h = 226.0 - UV.y * 274.0; // 越高越远离脚点。
	float breath = 0.86 + 0.14 * sin(elapsed * 2.15); // 缓慢起伏，避免用闪烁抢过攻击动作。
	vec2 current = vec2(x * 0.018 + elapsed * 0.54, h * 0.024 - elapsed * 0.69); // 主烟流朝斜上方移动。
	float swelling = noise_field(current * 0.62); // 较大的卷烟体积。
	float grain = noise_field(current * 1.82 + vec2(swelling * 1.75, -swelling * 0.8)); // 被大尺度烟流撕开的边缘。
	float lean = mix(11.0, 55.0, smoothstep(-4.0, 162.0, h)); // 火云从脚旁往背后抬升。
	float roll = (swelling - 0.5) * (37.0 + 18.0 * fury); // 火云边缘不断卷进轮廓。
	float width = mix(115.0, 69.0, smoothstep(12.0, 198.0, h)) + 22.0 * fury; // 脚下宽、肩后窄。
	float height_limit = 151.0 + 53.0 * fury; // 狂暴后可以在肩甲上方看到烟焰。
	float plume = (1.0 - smoothstep(0.22, 1.0, abs(x - lean - roll) / width))
		* smoothstep(-18.0, 11.0, h) * (1.0 - smoothstep(54.0 + 38.0 * fury, height_limit, h)); // 二阶段的烟焰保持在肩后再逐渐散开。
	float soot = plume * smoothstep(0.27, 0.72, 0.64 * swelling + 0.36 * grain) * breath; // 沉暗的主烟层。
	float rim = plume * smoothstep(0.53, 0.78, grain) * (1.0 - smoothstep(0.38, 0.67, swelling)); // 薄烟中的断续红边。

	// 灰烬贴地凝结成零碎火纹，留出间隙以辨认植物与冲锋线。
	vec2 feet = vec2((x - 5.0) / (124.0 + 28.0 * fury), (h + 11.0) / (29.0 + 5.0 * fury)); // 压扁的脚下范围。
	float radius = length(feet); // 距离脚下中心的归一化椭圆半径。
	float fissure = noise_field(vec2(x * 0.057 + elapsed * 0.16, h * 0.18)); // 裂纹边缘缓慢变化。
	float ash = (1.0 - smoothstep(0.2, 1.08, radius)) * (0.34 + 0.18 * grain); // 烟落下后形成的低矮暗影。
	float fracture = abs(radius - 0.64 - 0.22 * fissure); // 让裂纹沿地面起伏而断开。
	float seam = (1.0 - smoothstep(0.014, 0.054, fracture))
		* smoothstep(0.51, 0.73, fissure) * (0.37 + 0.52 * fury); // 细亮红纹与暗影分开，避免形成连续的范围圈。

	// 稀疏的火屑斜向上升；背景风沙仍保留各自的颜色和速度。
	vec2 drift = vec2(x + elapsed * (28.0 + 24.0 * fury), h - elapsed * (24.0 + 22.0 * fury)); // 火屑沿逆坐标采样上扬。
	vec2 sparks_uv = drift / vec2(29.0, 21.0); // 每格最多一个颗粒。
	vec2 spark_id = floor(sparks_uv); // 火屑的恒定网格编号。
	float seed = hash_cell(spark_id); // 决定这格是否亮起及亮起的节奏。
	vec2 spark_offset = vec2(0.2 + seed * 0.6, 0.2 + hash_cell(spark_id + 17.0) * 0.6); // 让中心避开格子边界。
	vec2 spark = fract(sparks_uv) - spark_offset; // 当前像素相对火星中心的距离。
	spark.x += spark.y * 0.68;
	float ember = (1.0 - smoothstep(0.025, 0.12, length(spark * vec2(1.0, 2.35))))
		* step(0.50 - 0.15 * fury, seed) * (0.6 + 0.4 * sin(elapsed * 3.6 + seed * 24.0)); // 短促而柔和的火屑核心。
	float ember_field = (1.0 - smoothstep(0.48, 1.0, abs((x - 9.0) / (136.0 + 31.0 * fury))))
		* smoothstep(-22.0, 7.0, h) * (1.0 - smoothstep(42.0, 178.0 + 29.0 * fury, h)); // 火屑在外缘逐渐变少。
	ember *= ember_field;

	float shade = max(soot * (0.83 + 0.12 * fury), ash); // 大块暗部维持黑将军的重量感。
	float heat = seam + rim * (0.35 + 0.6 * fury) + ember * 1.6; // 暗红边光与少量高亮火屑。
	vec3 coal = mix(vec3(0.040, 0.024, 0.053), vec3(0.18, 0.032, 0.068), grain * (0.32 + fury * 0.54)); // 深紫炭烟过渡到狂暴暗红。
	vec3 glow = mix(vec3(0.57, 0.11, 0.14), vec3(1.0, 0.48, 0.19), ember); // 热点颜色与风沙的土黄形成层次。
	float alpha = clamp(shade + heat * 0.71, 0.0, 0.91); // 保留烟焰外侧的透明度和地面细节。
	COLOR = vec4(mix(coal, glow, clamp(heat * 1.23, 0.0, 1.0)), alpha * COLOR.a);
}
