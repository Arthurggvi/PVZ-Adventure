// 雨中舞的水彩罩染和纸面上的颜料雨。中心保持低覆盖，冷暖水痕从边缘漫开。
shader_type canvas_item;
render_mode unshaded;

// 与正式卡片加速共用的秒数。
uniform float seconds = 0.0;
// 施法入场和持续时间结束时的透明度。
uniform float strength = 0.0;
// 纸张从下方逐渐吸干。
uniform float retreat = 0.0;
// 低画质省去一层雨丝和纸纹。
uniform bool fine_rain = true;

// 每滴颜料的固定种子，暂停后保持不动。
float sample_ink(vec2 q) {
	vec3 v = fract(vec3(q.xyx) * vec3(0.1031, 0.1030, 0.0973)); // 当前格内的染色差异。
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

// 格点间的低频流动边缘。
float paper(vec2 p) {
	vec2 i = floor(p); // 当前纸面格点。
	vec2 w = smoothstep(vec2(0.0), vec2(1.0), fract(p)); // 纤维之间自然过渡。
	return mix(mix(sample_ink(i), sample_ink(i + vec2(1, 0)), w.x),
		mix(sample_ink(i + vec2(0, 1)), sample_ink(i + vec2(1, 1)), w.x), w.y);
}

// 每滴下方是一粒较圆的厚色，上方逐渐脱开纸面。
float bristles(vec2 p, vec2 grid, float speed) {
	vec2 cell = vec2(p.x - p.y * 0.17, p.y) * grid - vec2(0, seconds * speed); // 斜风中的雨。
	float s = sample_ink(floor(cell)); // 决定疏密和长度。
	vec2 v = fract(cell) - vec2(0.17 + s * 0.65, 0.74); // 底部落点。
	float line = smoothstep(-0.56, -0.02, v.y) * (1.0 - smoothstep(-0.02, 0.0, v.y)); // 尾部收尖。
	float head = 1.0 - smoothstep(0.035, 0.14, length(v * vec2(1, 4.4))); // 浓色的笔尖。
	return max(head, line * (1.0 - smoothstep(0.018, 0.094, abs(v.x)))) * smoothstep(0.48, 0.87, s);
}

void fragment() {
	vec2 p = UV; // 水面覆盖在卡槽以下。
	float window = smoothstep(0.115, 0.275, p.y) * (1.0 - retreat * p.y); // 按进度吸干水分。
	vec2 scroll = vec2(0.17, -0.097) * seconds; // 漫反射缓缓移动，与雨点速度分离。
	float grain = paper(p * vec2(10.0, 5.5) + scroll); // 柔和的积色。
	float wet = grain + 0.29 * paper(p * vec2(39.0, 22.0) + scroll * 0.6); // 吸水纸上不齐的轮廓。
	float drip = 0.45 * bristles(p, vec2(64, 6.7), 4.72); // 慢层。
	if (fine_rain) {
		wet += 0.045 * sample_ink(floor(FRAGCOORD.xy));
		drip += 0.31 * bristles(p + vec2(0.17), vec2(134, 9), 8.7);
	}
	float rim = abs(p.x - 0.5) * 1.68 + 0.39 * p.y + wet * 0.27; // 下方和两侧的绣球花冷影。
	float spread = 0.5 * smoothstep(0.87, 0.89, rim) + 0.5 * smoothstep(0.965, 1.02, rim); // 多次晕染留下水线。
	float bloom = smoothstep(0.1, 1.4, seconds) * smoothstep(0.39, 0.96, p.y); // 颜料下沉。
	vec3 indigo = mix(vec3(0.22, 0.16, 0.5), vec3(0.12, 0.36, 0.58), grain); // 群青与湖蓝。
	vec3 rose = mix(vec3(0.98, 0.43, 0.50), vec3(1.0, 0.76, 0.51), grain); // 薄霞和藤黄。
	vec3 wash = mix(indigo, rose, smoothstep(0.80, 0.99, p.x + 0.20 * (1.0 - p.y) + wet * 0.1)); // 暖光从右侧照入。
	float coat = 0.071 + 0.20 * spread + 0.11 * bloom * wet; // 中心透出原棋盘。
	vec3 hue = mix(vec3(0.65, 0.91, 1.0), vec3(1.0, 0.90, 0.72), smoothstep(0.46, 0.83, p.x + 0.18 * grain)); // 笔锋迎光。
	COLOR = vec4((wash * coat + hue * drip) / (coat + drip), min(0.64, coat + drip) * strength * window);
}
