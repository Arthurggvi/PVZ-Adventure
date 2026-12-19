shader_type canvas_item;
render_mode unshaded;

// 0 为寒潮，1 为尾击浪，2 为米白色回春光。
uniform int motif = 0;
// 和共用 Cut-in 同步的实际秒数；0 时透明。
uniform float age = 0.0;
// 尾击时刻由世界演出的时间轴提供，描绘浪纹不单独计时。
uniform float impact_at = 0.0;

// 以 d 为距离、width 为半宽的软边波纹。
float ridge(float d, float width) {
	return 1.0 - smoothstep(0.0, width, abs(d));
}

void fragment() {
	vec2 p = UV;
	vec3 color = vec3(0.28, 0.72, 0.98);
	float opacity = 0.0;
	if (motif == 0) {
		// 一道带碎裂高光的寒潮横跨棋盘，薄冰在浪尖后短暂停留。
		float front = -0.14 + age * 2.00;
		float d = p.x + sin(p.y * 13.0) * 0.045 + p.y * 0.15 - front;
		float facets = 0.35 + 0.65 * abs(sin(p.y * 37.0 + p.x * 18.0));
		float core = ridge(d, 0.055) * facets;
		float mist = ridge(d + 0.13, 0.26);
		float ice = smoothstep(0.06, 0.31, -d) * (1.0 - smoothstep(0.53, 1.10, age));
		float vein = pow(max(0.0, sin(p.x * 67.0 - p.y * 58.0)), 15.0) * facets;
		color = mix(vec3(0.16, 0.48, 0.84), vec3(0.84, 0.99, 1.0), clamp(core + vein * 0.24, 0.0, 1.0));
		opacity = core * 0.65 + mist * 0.15 + ice * (0.13 + vein * 0.13);
	} else if (motif == 1) {
		// 撞击之后，三条软硬有别的浪脊朝击退方向拉开。
		float impact = max(0.0, age - impact_at);
		float d = p.x + (p.y - 0.54) * (p.y - 0.54) * 0.94 - 0.38 - impact * 1.8;
		float strands = 0.45 + 0.55 * abs(sin(p.y * 29.0 - p.x * 9.0));
		float crest = ridge(d, 0.046) + ridge(d + 0.13, 0.036) * 0.55;
		float strip = ridge(d + 0.10, 0.24);
		color = mix(vec3(0.03, 0.65, 0.72), vec3(0.84, 1.0, 0.99), clamp(crest, 0.0, 1.0));
		opacity = (crest * 0.64 * strands + strip * 0.26) * smoothstep(0.0, 0.07, impact)
			* (1.0 - smoothstep(0.34, 0.68, impact));
	} else {
		// 温暖的两圈脉冲从中心抬起，让定点治疗光比全场泛光更清楚。
		vec2 centered = (p - vec2(0.48, 0.58)) * vec2(1.0, 0.78);
		float radius = length(centered);
		float front = age * 0.97 - 0.08;
		float corona = ridge(radius - front, 0.105) + ridge(radius - front + 0.115, 0.060) * 0.48;
		float haze = 1.0 - smoothstep(0.02, 0.54, radius);
		color = mix(vec3(0.60, 0.86, 0.46), vec3(1.0, 0.91, 0.61), min(1.0, corona));
		opacity = (corona * 0.31 + haze * 0.13) * (1.0 - smoothstep(0.48, 1.04, age));
	}
	float border = smoothstep(0.0, 0.09, p.x) * smoothstep(0.0, 0.09, 1.0 - p.x)
		* smoothstep(0.0, 0.12, p.y) * smoothstep(0.0, 0.12, 1.0 - p.y);
	COLOR = vec4(color, opacity * border * smoothstep(0.0, 0.10, age)
		* (1.0 - smoothstep(0.84, 1.12, age)));
}
