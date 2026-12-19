// 狸狸子的编译窗口。阶梯擦幕、终端边框和显像管纹理在同一遍绘制中合成。
shader_type canvas_item;
render_mode unshaded;

// 共用 Cut-in 提交的主题色、擦幕边界、场景暗位和错帧位移。
uniform vec4 accent : source_color = vec4(0.55, 0.91, 0.79, 1.0);
uniform float leading_edge = 1.36;
uniform float trailing_edge = 1.36;
uniform float dim = 0.0;
uniform float travel = 0.0;

// 共用幕布协议；只有外部启用裂幕时才增加故障条偏移。
uniform float blade_exit = 0.0;

// [key] 为数值行号；固定取样使条块在同一节拍内保持稳定。
float noise_row(float key) {
	return fract(fract(key * 0.1031) * (key + 19.19));
}

// [point] 使用视口 UV，[low] 与 [high] 是轴对齐窗口的两个角。
float window_rect(vec2 point, vec2 low, vec2 high) {
	vec2 inside = step(low, point) * step(point, high); // 两轴同时进入窗口才显示。
	return inside.x * inside.y;
}

void fragment() {
	vec2 p = UV; // 与共用立绘和标题对齐的画幅坐标。
	float row = floor(p.y * 32.0); // 每一条扫描道独立错一小段。
	float beat = floor(travel * 7.0); // 幕布时间轴驱动离散故障。
	float tearing = max(smoothstep(-0.23, 0.62, leading_edge), 1.0 - smoothstep(0.47, 1.33, trailing_edge)); // 稳定段恢复整齐。
	float step_offset = (noise_row(row * 3.0 + beat) - 0.5) * (0.26 * tearing + 0.12 * blade_exit); // 撕裂沿像素行排列。
	float scan_x = p.x + step_offset + (p.y - 0.5) * 0.12; // 略带角度的阶梯擦幕。
	float reveal = smoothstep(leading_edge - 0.004, leading_edge + 0.004, scan_x)
		* (1.0 - smoothstep(trailing_edge - 0.004, trailing_edge + 0.004, scan_x)); // 只绘制两条擦幕边界之间。
	float height_from_center = abs(p.y - 0.50 + (p.x - 0.5) * 0.044); // 稍倾的主幕让上下露出战场。
	float ribbon = 1.0 - smoothstep(0.225, 0.231, height_from_center); // 主幕边缘低对比抗锯齿。
	float rim = 1.0 - smoothstep(0.0011, 0.0039, abs(height_from_center - 0.225)); // 主幕的两条扫描边。
	float edge_dist = min(abs(scan_x - leading_edge), abs(scan_x - trailing_edge)); // 当前像素到最近擦幕边缘的距离。
	float edge = (1.0 - smoothstep(0.003, 0.035, edge_dist)) * ribbon * tearing; // 仅在撕开的边沿点亮。

	float terminal = window_rect(p, vec2(0.069, 0.315), vec2(0.507, 0.690)); // 左侧终端把标题围在低对比区域。
	float terminal_body = window_rect(p, vec2(0.071, 0.318), vec2(0.505, 0.687)); // 内框比外框各缩一条细线。
	float terminal_head = window_rect(p, vec2(0.071, 0.321), vec2(0.505, 0.354)); // 终端顶栏。
	float indicator = window_rect(p, vec2(0.084, 0.332), vec2(0.090, 0.342))
		+ window_rect(p, vec2(0.097, 0.332), vec2(0.103, 0.342)); // 两颗状态灯。
	float warning = window_rect(p, vec2(0.110, 0.332), vec2(0.116, 0.342)); // 故障灯与下方色散共用玫红。
	float progress_x = (p.x - 0.085) / 0.407; // 顶层终端的进度格由幕布时间轴推进。
	float segments = window_rect(p, vec2(0.085, 0.657), vec2(0.492, 0.665))
		* (1.0 - step(0.83, fract(progress_x * 26.0))); // 底部刻度低于字图的可读区域。
	float filled = 1.0 - step(clamp((travel - 0.26) / 1.65, 0.0, 0.88), progress_x); // 保留最后几格给战场的真实回执。
	float registration = window_rect(p, vec2(0.558, 0.331), vec2(0.932, 0.670))
		- window_rect(p, vec2(0.559, 0.333), vec2(0.931, 0.668)); // 立绘背后的取景框。
	float ticks = 1.0 - step(0.08, fract(p.x * 65.0)); // 下方取样标尺刻度。
	float ruler = ticks * window_rect(p, vec2(0.553, 0.686), vec2(0.961, 0.705)); // 标尺和取景框对齐。
	float grid_x = 1.0 - smoothstep(0.006, 0.031, abs(fract(p.x * 42.0) - 0.5)); // 立绘区域的列线。
	float grid_y = 1.0 - smoothstep(0.010, 0.032, abs(fract(p.y * 24.0) - 0.5)); // 立绘区域的行线。
	float grid = max(grid_x, grid_y) * window_rect(p, vec2(0.528, 0.299), vec2(0.955, 0.699)); // 网格让开标题。
	float halo = 1.0 - smoothstep(0.04, 0.52, length((p - vec2(0.73, 0.50)) * vec2(1.3, 1.85))); // 压在人物背后的柔光。
	float cell = floor(p.x * 58.0 + beat * 0.36); // 终端周围的碎片只在像素格上变换。
	float packet = step(0.86, noise_row(cell * 11.0 + row * 27.0 + beat))
		* (1.0 - step(0.22, fract(p.y * 32.0))) * (1.0 - terminal_body); // 保持字图背后干净。
	float striping = 0.5 + 0.5 * cos(p.y * 942.48); // 低幅度的显像管纹理。
	vec3 ink = vec3(0.033, 0.034, 0.068); // 两层深色基底。
	vec3 mint = mix(accent.rgb, vec3(0.75, 1.0, 0.91), 0.45); // 扫描描边与终端灯。
	vec3 rose = vec3(0.95, 0.39, 0.64); // 故障灯和阶梯处色散。
	vec3 panel = ink + accent.rgb * (0.026 + 0.16 * halo + 0.015 * striping + 0.09 * grid); // 人物侧的柔光与细网。
	panel = mix(panel, ink * 0.72 + accent.rgb * (0.026 + 0.09 * terminal_head), terminal_body); // 降低终端内背景亮度。
	panel += mint * ((terminal - terminal_body) * 0.44 + indicator * 0.48 + registration * 0.30 + ruler * 0.36); // 终端边与绿灯。
	panel += rose * (warning * 0.63 + packet * 0.20 + edge * 0.29); // 只点亮局部玫红。
	panel += mint * segments * (0.10 + filled * 0.37); // 暗格和已填刻度共用同一条细边。
	panel += mint * (rim * 0.45 + edge * 0.51); // 错位擦幕的薄亮芯。
	float overlay = max(ribbon * 0.96, rim * 0.72) * reveal; // 幕外只保留短暂压暗。
	float opacity = overlay + dim * 0.57 * (1.0 - overlay); // 战场能透过幕外阴影。
	COLOR = vec4(mix(ink * 0.60, panel, overlay / max(opacity, 0.001)), opacity);
}
