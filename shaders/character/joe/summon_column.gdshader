shader_type canvas_item;
render_mode unshaded, blend_mix;

// 单根柱体真实世界宽高；多束光共用同一柱面，不增渲染目标。
uniform vec2 dimensions = vec2(320.0, 800.0);
// 原完整动作时钟，禁止另用TIME漂移事件。
uniform float clock = 0.0;
// 各道路独立的确定性相位。
uniform float seed = 0.0;
// 原裂口开合包络，零至一。
uniform float intensity = 0.0;
// 裂口向桥面伸展的原进度。
uniform float reach = 0.0;
// 与真实落地cue同刻的回照，零至一。
uniform float impact = 0.0;
// 解析柱内坐标，不依赖任何图像纹理。
varying vec2 column_uv;

// 固定空间格点哈希，不产生屏幕分辨率相关图案。
float noise_hash(vec2 point) {
	point = fract(point * vec2(123.34, 456.21));
	point += dot(point, point + 45.32);
	return fract(point.x * point.y);
}
// 平滑随机格场；云鞘的主体与折叠使用同一连续世界场。
float noise_field(vec2 point) {
	vec2 cell = floor(point); // 当前空间格。
	vec2 fraction = fract(point); // 连续格内权重。
	fraction = fraction * fraction * (3.0 - 2.0 * fraction);
	return mix(mix(noise_hash(cell), noise_hash(cell + vec2(1.0, 0.0)), fraction.x),
		mix(noise_hash(cell + vec2(0.0, 1.0)), noise_hash(cell + vec2(1.0)), fraction.x), fraction.y);
}
// 原两个固定频段保留；宽云团与细折叠相互错位，不增加纹理采样。
float billow(vec2 point) {
	return noise_field(point) * 0.66 + noise_field(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * point * 2.13 + vec2(11.7)) * 0.34;
}
void vertex() {
	column_uv = vec2(VERTEX.x / dimensions.x + 0.5, VERTEX.y / dimensions.y);
}
void fragment() {
	vec2 p = column_uv; // 横向零至一，纵向从裂口到实际桥面。
	float axis = (p.x - 0.5) * 2.0; // 有符号柱内横距。
	float vapor = billow(vec2(axis * 2.4 + seed, p.y * 5.5 - clock * 1.1)); // 原频段和流速保留，承担大块蓝雾密度。
	float folds = noise_field(vec2(axis * 8.0 + vapor * 2.5, p.y * 13.0 - clock * 3.7 + seed)); // 原中尺度折叠，没有减少细节。
	float drift = (vapor - 0.5) * 0.17 + sin(p.y * 4.3 + seed + clock * 0.61) * 0.045; // 宽雾的缓慢翻卷，不画细长蛇形白线。
	float radial = (axis + drift) / mix(0.82, 1.12, p.y); // 向桥面展开的空气体积。
	float rays = 0.0; // 五束宽光仍完整保留，束间通过低密度蓝雾连接。
	float scatter = 0.0; // 原五束各自的外散射。
	float highlights = 0.0; // 白光只出现在局部碎开的短核，不贯穿全高。
	for (int strand = 0; strand < 5; strand++) { // 固定五束，无逐帧节点或CPU几何。
		float lane = float(strand) - 2.0; // 柱内错开的束号。
		float curve = lane * 0.155 + sin(seed + lane * 1.83) * 0.055; // 固定不等距束心，避免规则平行栅栏。
		curve += sin(p.y * (3.5 + lane * 0.23) + seed + lane * 1.83 - clock * 0.42) * 0.038 + (folds - 0.5) * 0.065; // 同一云内的小幅偏折。
		float width = 0.092 + vapor * 0.064 + (1.0 - abs(lane) * 0.30) * 0.026; // 宽束交叠成软光体，白核另用局部门控。
		float distance = (radial - curve) / width; // 各束归一半径。
		float flicker = sin(p.y * 7.0 - clock * 3.2 + lane * 2.37); // 原连续流动相位，避免整根反复开关。
		float pulse = 0.48 + 0.52 * smoothstep(0.16, 0.82, vapor + flicker * 0.16); // 不同高度在同一云中渐变。
		float segment = smoothstep(0.58, 0.85, folds + flicker * 0.16); // 短白核在高密度局部显露，不能连成长条。
		rays += exp(-distance * distance) * pulse;
		scatter += exp(-distance * distance * 0.22) * (0.45 + vapor * 0.55);
		highlights += exp(-distance * distance * 5.0) * segment * pulse;
	}
	float fog = exp(-radial * radial * 2.35) * (0.46 + vapor * 0.70); // 宽阔蓝雾承担主体，五束只是内部照明。
	float veil = exp(-axis * axis * 1.55) * (0.38 + folds * 0.62); // 明暗翻卷保留真实桥面纵深。
	float front = 1.0 - smoothstep(reach, reach + 0.055, p.y); // 原伸展前沿。
	float ends = smoothstep(0.0, 0.045, p.y) * (1.0 - smoothstep(0.985, 1.0, p.y)); // 与裂口及接地池无硬缝。
	float edge = 1.0 - smoothstep(0.68, 1.0, abs(axis)); // 柱面矩形边缘严格透明。
	float surge_distance = (p.y - 0.94) / 0.24; // 原落地后从桥面向上返照的高度。
	float surge = exp(-surge_distance * surge_distance) * impact; // 原时刻的一次回流。
	vec3 silver_fog = mix(vec3(0.16, 0.31, 0.51), vec3(0.39, 0.62, 0.86), vapor); // 连续冷蓝雾，避免五股灰白硬条。
	vec3 white = vec3(0.90, 0.98, 1.0); // 原白热芯的冷色边。
	vec3 radiance = silver_fog + vec3(0.31, 0.59, 0.95) * (rays * 0.19 + scatter * 0.095);
	radiance += white * (highlights * 0.26 + surge * 0.62); // 白热集中在当前接触回照，不沿所有柱整段常亮。
	float opacity = clamp(fog * 0.34 + veil * 0.10 + scatter * 0.065 + rays * 0.095 + surge * fog * 0.25, 0.0, 0.78); // 更宽的软体积取代窄亮条，没有减少光束或空间频段。
	COLOR = vec4(radiance, opacity * intensity * front * ends * edge);
}
