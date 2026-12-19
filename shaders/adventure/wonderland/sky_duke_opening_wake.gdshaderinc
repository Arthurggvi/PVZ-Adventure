// 画面归一坐标到领机原画的逆变换，与机身实际绘制姿态共用。
uniform vec4 opening_wake_x = vec4(0.0);
uniform vec3 opening_wake_y = vec3(0.0);
uniform bool opening_wake_enabled = false;
uniform sampler2D opening_wake_tail : filter_linear, repeat_disable, hint_default_white;

// x 为机体的透出比例，y 为部分遮挡时的气流染色权重。
vec2 sky_duke_opening_wake(vec2 screen_uv) {
	vec3 screen_point = vec3(screen_uv, 1.0);
	vec2 aircraft = vec2(dot(opening_wake_x.xyz, screen_point), dot(opening_wake_y, screen_point));
	float age = opening_wake_x.w;
	float y = aircraft.y;
	// 机身范围内贴原画尾缘，两侧让尾流外扩并逐渐拐弯，不向整条棋盘延伸硬直切线。
	float contour = smoothstep(-0.15, 0.14, y) * (1.0 - smoothstep(0.86, 1.18, y));
	float outer = 0.73 + 0.08 * cos((y - 0.51) * 2.8) + clamp(abs(y - 0.51) - 0.40, 0.0, 1.2) * 0.10;
	float tail = mix(outer, texture(opening_wake_tail, vec2(clamp(y, 0.0, 1.0), 0.5)).r, contour);
	// 只在柔边内扰动显形，已经飞过的原画不再变色。
	float shear = 0.028 * sin(y * 39.0 + age * 17.0) + 0.015 * sin(y * 71.0 - aircraft.x * 11.0 - age * 24.0);
	float width = mix(0.31, 0.25, contour);
	float reveal = smoothstep(-0.07, width, aircraft.x - tail + shear);
	return vec2(reveal, 4.0 * reveal * (1.0 - reveal));
}
