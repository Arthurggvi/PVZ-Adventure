shader_type canvas_item;
render_mode unshaded;

// 中子星的动作秒数，暂停时火焰同步停住。
uniform float clock = 0.0;
// 吞噬开始和结束时平滑点燃、熄灭蓝火。
uniform float intensity = 0.0;
// 每笔实际扣款引发的短促火势波峰。
uniform float pulse = 0.0;

// [p] 是噪声格点，返回确定性的 0 至 1 亮度。
float hash_grid(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// 平滑插值 [p] 周围的格点，使火焰边缘连续翻卷。
float noise_grid(vec2 p) {
	vec2 cell = floor(p); // 左上格点。
	vec2 weight = smoothstep(vec2(0.0), vec2(1.0), fract(p)); // 格点之间的平滑权重。
	return mix(mix(hash_grid(cell), hash_grid(cell + vec2(1.0, 0.0)), weight.x),
		mix(hash_grid(cell + vec2(0.0, 1.0)), hash_grid(cell + vec2(1.0)), weight.x), weight.y);
}

// 返回 [p] 处的蓝色外焰和白热内芯。[root]、[height]、[width] 和 [lean] 均为 HUD 像素，[seed] 分开各簇火苗的翻卷相位。
vec2 flame_tongue(vec2 p, vec2 root, float height, float width, float lean, float seed) {
	float rise = (root.y - p.y) / (height + pulse * 9.0); // 沿 HUD 向上，扣款时抽高火苗。
	float lengthwise = clamp(rise, 0.0, 1.0); // 火苗根部至尖端的插值进度。
	float roll = noise_grid(vec2(seed + p.x * 0.085, p.y * 0.11 + clock * 8.0)); // 大股燃气向上翻卷。
	float detail = noise_grid(vec2(seed * 1.7 + p.x * 0.26, p.y * 0.29 + clock * 16.0)); // 火苗边缘更快的小尺度流动。
	float bend = lengthwise * (lean + (roll - 0.5) * 22.0) + sin(rise * 9.0 - clock * 9.5 + seed) * 2.0; // 主流向外翻卷，火尖的摆幅大于根部。
	float span = mix(width, 1.6, lengthwise) * (0.72 + 0.54 * roll); // 火苗向尖端收细。
	float across = abs(p.x - root.x - bend) / span; // 离火苗中心线的相对横向距离。
	float end = rise + (detail - 0.43) * 0.28; // 翻卷时长短不齐的火焰尖端。
	float envelope = smoothstep(-0.16, 0.04, rise) * (1.0 - smoothstep(0.59, 1.0, end)); // 根部和尖端都柔化。
	float body = (1.0 - smoothstep(0.44, 1.21, across + detail * 0.22)) * envelope; // 蓬起的蓝色外焰。
	float core = (1.0 - smoothstep(0.10, 0.65, across)) * envelope * (0.16 + 0.77 * roll); // 火芯随燃气起伏，在部分火舌卷入外焰。
	return vec2(body, core);
}

void fragment() {
	vec2 p = UV * 112.0; // 阳光图标中心位于局部 (56, 38)，数字留在中间可读区域。
	vec2 left = flame_tongue(p, vec2(22.0, 94.0), 66.0, 16.0, -8.0, 3.0); // 以槽底为根的厚火舌。
	left = max(left, flame_tongue(p, vec2(32.0, 91.0), 34.0, 12.0, -14.0, 15.0));
	left = max(left, flame_tongue(p, vec2(23.0, 44.0), 42.0, 13.0, -6.0, 24.0));
	vec2 right = flame_tongue(p, vec2(93.0, 94.0), 60.0, 15.0, 4.0, 41.0); // 各簇火苗交错上冲，槽面中央留给图标和数字。
	right = max(right, flame_tongue(p, vec2(80.0, 91.0), 39.0, 12.0, 13.0, 52.0));
	right = max(right, flame_tongue(p, vec2(91.0, 48.0), 44.0, 14.0, 6.0, 65.0));
	vec2 flames = max(left, right); // 两侧各自翻卷，图标和原数字基本留空。
	float base_wave = noise_grid(vec2(p.x * 0.12, clock * 5.6)); // 槽底亮缝随火苗一起翻动。
	float rim_distance = abs(p.y - 89.0 + base_wave * 4.0); // 距槽底边缘的像素数。
	float base = (1.0 - smoothstep(1.0, 9.0, rim_distance)) * (1.0 - smoothstep(25.0, 38.0, abs(p.x - 56.0))); // 柔和的蓝色槽底热边。
	float body = max(flames.x, base * (0.55 + 0.23 * pulse)); // 蓝色外焰和槽边贴合。
	float core = max(flames.y, base * base_wave * 0.45); // 最亮的白蓝火芯保持局部。
	float embers = 0.0; // 槽沿逸出的亮屑汇总。
	for (int index = 0; index < 5; index++) { // 数量固定，只在边缘生成。
		float seed = float(index) * 1.37; // 各火星错开出现。
		float age = fract(clock * (0.7 + seed * 0.05) + seed); // 火星沿边缘向上浮动的阶段。
		float side = mod(float(index), 2.0) * 2.0 - 1.0; // 左右两侧交替起粒。
		vec2 spark = vec2(56.0 + side * (32.0 + age * 12.0 + sin(seed + age * 8.0) * 4.0), 84.0 - age * (76.0 + pulse * 10.0)); // 亮屑逐渐散向槽外。
		embers = max(embers, (1.0 - smoothstep(0.6, 2.1, length(p - spark))) * sin(age * 3.14159));
	}
	vec3 tint = mix(vec3(0.09, 0.30, 0.97), vec3(0.53, 0.93, 1.0), smoothstep(0.07, 0.73, max(core, embers))); // 深蓝焰与银蓝热芯。
	float edge = smoothstep(0.0, 6.0, p.x) * smoothstep(0.0, 5.0, p.y) * (1.0 - smoothstep(106.0, 112.0, p.x)); // 绘制矩形边缘自然隐去。
	float alpha = min(0.97, max(body * (0.91 + 0.33 * pulse), embers)) * intensity * edge; // 扣款的瞬间增强边缘亮度。
	COLOR = vec4(tint, alpha);
}
