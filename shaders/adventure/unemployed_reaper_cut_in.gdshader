shader_type canvas_item;
render_mode unshaded;

// 共用 Cut-in 时钟提交主题色、斜切位置、裂幕与黑位。
uniform vec4 accent : source_color = vec4(0.69, 0.44, 1.0, 1.0);
uniform float leading_edge = 1.36;
uniform float trailing_edge = 1.36;
uniform float blade_exit = 0.0;
uniform float dim = 0.0;
uniform float travel = 0.0;

// [distance] 为离锋刃的有符号距离，[width] 为纸面细亮边的宽度。
float edge_line(float distance, float width) {
	return 1.0 - smoothstep(width, width + max(fwidth(distance), 0.001), abs(distance));
}

void fragment() {
	vec2 p = UV - vec2(0.5); // 中心坐标使两边宽度随实际画幅统一。
	float slope = p.y + p.x * 0.158; // 向右扬起的幕面，与立绘的镰锋呼应。
	float band = abs(slope); // 到深色主幕中心的距离。
	float sweep = UV.x + p.y * 0.77; // 擦幕和斜刀保持不同角度。
	float enter = smoothstep(leading_edge - 0.010, leading_edge + 0.009, sweep); // 入场斜纸边。
	float leave = 1.0 - smoothstep(trailing_edge - 0.010, trailing_edge + 0.009, sweep); // 非裂幕退场纸边。
	float span = enter * leave; // 可见幕片。
	float ribbon = 1.0 - smoothstep(0.216, 0.227, band); // 保留暗底中原字形的可读边缘。
	float seam = edge_line(band - 0.219, 0.0013) + edge_line(band - 0.233, 0.00058) * 0.41; // 两重边沿使用不同亮度，不在字图上泛白。
	float curve = 0.037 * sin(p.x * 7.1 + travel * 0.65) - p.x * p.x * 0.078; // 弧弯像轻掠刀锋。
	float fold = abs(slope - curve); // 弯曲亮面只聚在肖像肩侧。
	float roll = smoothstep(0.15, 0.62, UV.x) * smoothstep(0.016, 0.16, band); // 左侧标题区压住光泽。
	float silk = (1.0 - smoothstep(0.02, 0.216, abs(fold - 0.134))) * roll; // 极低频的披风反光。
	float rivet = edge_line(fold - 0.179, 0.00065) * roll; // 细折线在收刀时才掠过。
	float seam_wet = 0.40 + 0.33 * pow(max(0.0, cos(UV.x * 12.0 + travel * 2.10)), 3.0); // 边线亮点随滑动。
	vec3 obsidian = vec3(0.011, 0.010, 0.021); // 字图区域的近黑基底和场地暗位。
	vec3 metal = mix(accent.rgb, vec3(0.94, 0.93, 1.0), 0.64); // 亮脊偏冷银，由流动位置决定何时露面。
	float halo = 1.0 - smoothstep(0.02, 0.57, length(vec2((UV.x - 0.73) * 1.42, slope * 2.33))); // 控制背后光场。
	float has_etch = smoothstep(0.35, 0.76, UV.x) * smoothstep(0.09, 0.208, band); // 压刻纹避开整张标题。
	float steel = 0.49 + 0.51 * sin(48.0 * p.x + 79.0 * slope + 2.8 * sin(9.2 * fold) - travel * 1.17); // 斜向拉丝随光扫过。
	float facet = smoothstep(0.82, 1.0, steel) * has_etch; // 只有布边与人物轮廓外一圈露出钢刻。
	float reflection = (1.0 - smoothstep(0.03, 0.19, abs((UV.x - 0.74) + 0.46 * fold - 0.06 * travel))) * roll; // 外沿短反光。
	vec3 color = obsidian + accent.rgb * (0.021 + halo * 0.13 + silk * 0.14) + metal * (rivet * 0.27 + seam * seam_wet + facet * 0.15 + reflection * 0.087); // 深处仍保持哑色。
	float split = abs(p.y - p.x * 0.76); // 与原立绘及标题撤出方向相反的刀口。
	float opening = blade_exit * 0.89; // 两片纸只在收幕时分开。
	float gap = smoothstep(0.0, 0.10, blade_exit); // 起手无真空。
	float intact = mix(1.0, smoothstep(opening, opening + 0.015, split), gap); // 从可见幕片割出一道空间。
	float blade = (1.0 - smoothstep(0.004, 0.032, abs(split - opening))) * gap * (1.0 - smoothstep(0.10, 0.65, blade_exit)); // 裂口翻开时的刀尖反光。
	float sweep_glow = (1.0 - smoothstep(0.009, 0.050, min(abs(sweep - leading_edge), abs(sweep - trailing_edge)))) * ribbon; // 含摆渡的非裂幕入与出。
	float area = max(ribbon * 0.975, max(seam, sweep_glow)) * span * intact; // 透明边只在实际幕片出现。
	float lit = blade * ribbon * span; // 斩线不越过卡槽或全画幅。
	float overlay = max(area, lit * 0.89);
	float opacity = overlay + dim * intact * (1.0 - overlay); // 裂缝直接交接给真实战场。
	COLOR = vec4(mix(obsidian, color + metal * (lit + sweep_glow * 0.36), overlay / max(opacity, 0.001)), opacity);
}
