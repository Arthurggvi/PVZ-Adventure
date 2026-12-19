// 局部 +X 指向喷口后方，火焰从口沿到尾端逐步降温和收窄。
shader_type canvas_item;
render_mode unshaded, blend_mix;

// X 是飞行时间（战斗秒），Y 是 0–1 的俯冲进度。
instance uniform vec2 exhaust_state = vec2(0.0);
// 保留喷口局部像素坐标，使热浪随弹体转动。
varying vec2 nozzle_point;

void vertex() {
	nozzle_point = VERTEX;
}

void fragment() {
	// 末段推力拉长火舌，两段相位打散固定周期的闪烁。
	float age = exhaust_state.x;
	float jet_length = mix(67.0, 91.0, exhaust_state.y) + 6.0 * sin(age * 23.0)
		+ 3.0 * sin(age * 39.0 + 0.8);
	float travel = clamp(nozzle_point.x / jet_length, 0.0, 1.1);
	float ripple = travel * 17.0 - age * 24.0;
	float flex = smoothstep(0.08, 0.78, travel);

	// 口沿保持稳定，沿流向移动的涡纹只拨动较远的火舌。
	float bend = (2.8 * sin(ripple * 0.53) + 1.4 * sin(ripple * 1.29)) * flex;
	float width = (8.0 + 4.0 * smoothstep(0.0, 0.24, travel))
		* (1.0 - 0.92 * pow(min(travel, 1.0), 1.33));
	width *= 1.0 + flex * (0.19 * sin(ripple) + 0.09 * sin(ripple * 1.97 + 0.7));
	float edge = abs(nozzle_point.y - bend) / max(width, 0.85);

	// 深橙的发光外沿与较实的金色内部在亮云和烟迹上都能区分。
	float halo = 1.0 - smoothstep(0.75, 2.12, edge);
	float orange = 1.0 - smoothstep(0.78, 1.19, edge);
	float gold = 1.0 - smoothstep(0.29, 0.73, edge);
	float core = (1.0 - smoothstep(0.09, 0.43, edge)) * (1.0 - smoothstep(0.26, 0.69, travel));
	float flicker = 0.5 + 0.5 * sin(ripple);
	vec3 heat = mix(vec3(0.61, 0.13, 0.026), vec3(1.0, 0.38, 0.049), orange);
	heat = mix(heat, vec3(1.0, 0.74, 0.18), gold * (0.82 + 0.18 * flicker) * (1.0 - 0.41 * travel));
	heat = mix(heat, vec3(1.0, 0.98, 0.84), core * (0.91 + 0.09 * flicker));
	float ends = smoothstep(-5.0, -0.6, nozzle_point.x) * (1.0 - smoothstep(0.73, 1.04, travel));
	COLOR *= vec4(heat, ends * (0.98 * orange + 0.23 * halo * (1.0 - orange)));
}
