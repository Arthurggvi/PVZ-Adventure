// 园丁碰撞点的一枚手绘撞击星。星心先闪，散笔随后离开纸面。
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

// 经过的归一化寿命、实际世界速度的单位方向和纸面在近景的宽度（米）。
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec3 travel_direction = vec3(1.0, 0.0, 0.0);
uniform float diameter = 1.15;
// 深梅褐墨线、琥珀切边与奶油黄星心，在窗光和暗色家具前均有轮廓。
uniform vec4 ink : source_color = vec4(0.255, 0.14, 0.175, 1.0);
uniform vec4 ochre : source_color = vec4(1.0, 0.665, 0.245, 1.0);
uniform vec4 cream : source_color = vec4(1.0, 0.966, 0.775, 1.0);

// 顺着冲量长芒勾一圈不对称的折角。相邻两角间的空白给独立的短笔留位置。
const vec2 CONTOUR[16] = {
	vec2(0.65, 0.10), vec2(0.17, 0.16), vec2(0.26, 0.44), vec2(0.015, 0.235),
	vec2(-0.14, 0.58), vec2(-0.15, 0.19), vec2(-0.48, 0.33), vec2(-0.23, 0.06),
	vec2(-0.59, -0.11), vec2(-0.19, -0.12), vec2(-0.27, -0.43), vec2(-0.025, -0.21),
	vec2(0.245, -0.49), vec2(0.16, -0.14), vec2(0.43, -0.19), vec2(0.24, -0.015)
};

void vertex() {
	vec4 center = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0); // 摄像机空间的真实接触点。
	center.xyz += normalize(-center.xyz) * 0.095; // 离开接触面的深度误差，前景遮挡仍由深度测试处理。
	vec2 projected = (VIEW_MATRIX * vec4(travel_direction, 0.0)).xy; // 世界来向在当前镜头平面上的投影。
	float angle = 0.30; // 正对镜头的冲量仍有清楚的斜向构图。
	if (length(projected) > 0.001) {
		float turn = atan(projected.y, projected.x) - angle; // 从斜向构图转向实际笔势的最短夹角。
		angle += atan(sin(turn), cos(turn)) * smoothstep(0.05, 0.26, length(projected));
	}
	vec2 axis = vec2(cos(angle), sin(angle)); // 纸片横轴沿撞击方向，纵轴与它正交。
	float pixel_meter = 2.0 * max(0.0, -center.z) / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y); // 这处深度一个像素的世界尺寸。
	float span = clamp(43.0 * pixel_meter, diameter, diameter * 1.40); // 远景留几笔可辨的线宽，近景保留米制比例。
	center.xy += (VERTEX.x * axis + VERTEX.y * vec2(-axis.y, axis.x)) * span;
	POSITION = PROJECTION_MATRIX * center;
}

// 求原画轮廓与 [p] 的带符号距离，以同一条轮廓套印墨边和金边。
float contour_distance(vec2 p) {
	float closest = 16.0; // 最近边段的距离平方。
	bool inside = false; // 水平射线穿过边界的奇偶性。
	vec2 a = CONTOUR[15]; // 第一段从末角闭合到起笔。
	for (int i = 0; i < 16; i++) { // 每次只投影到原画的一条边。
		vec2 b = CONTOUR[i]; // 边段终点。
		vec2 edge = b - a; // 有向边也用于判断射线的穿越方向。
		vec2 offset = p - a; // 待测点相对起点的位置。
		vec2 gap = offset - edge * clamp(dot(offset, edge) / dot(edge, edge), 0.0, 1.0); // 到有限边段的最短向量。
		closest = min(closest, dot(gap, gap));
		if ((a.y > p.y) != (b.y > p.y) && ((offset.x * edge.y < offset.y * edge.x) == (edge.y > 0.0))) {
			inside = !inside;
		}
		a = b;
	}
	return sqrt(closest) * (inside ? -1.0 : 1.0);
}

// 用一笔两端收尖、靠前稍宽的刀线表示脱离星心的速度笔触。
float nib(vec2 p, vec2 direction, float start, float end, float width) {
	float along = dot(p, direction); // 沿笔势的纵向坐标。
	float across = abs(dot(p, vec2(-direction.y, direction.x))); // 到笔画中轴的横向距离。
	float fraction = clamp((along - start) / (end - start), 0.0, 1.0); // 当前点从笔头到笔尾的位置。
	float taper = min(fraction / 0.31, (1.0 - fraction) / 0.69); // 距起笔约三分之一处的墨量最大。
	return max(across - width * taper, max(start - along, along - end));
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(1.0, -1.0); // 以纸面中心为原点，正 Y 指向画面上方。
	float aa = max(fwidth(p.x), fwidth(p.y)) * 0.63; // 按实际投影像素给细墨线留抗锯齿边缘。
	float punch = (0.52 + 0.20 * smoothstep(0.0, 0.16, progress)) * (1.0 - 0.91 * smoothstep(0.31, 0.79, progress)); // 星心快速展开，再朝接触点收拢；外侧保留断笔的空白。
	vec2 core = (p - vec2(0.045 * progress, 0.0)) / punch; // 星芒只顺冲量稍稍前探。
	float edge = contour_distance(core) * punch; // 星心的各层共用精确轮廓和笔尖。
	float core_alpha = (1.0 - smoothstep(-aa, aa, edge - 0.017 * punch)) * (1.0 - smoothstep(0.48, 0.74, progress)); // 核心较散笔先消退。
	vec3 color = mix(ink.rgb, ochre.rgb, 1.0 - smoothstep(-aa, aa, edge + 0.014 * punch)); // 墨线内印琥珀底色。
	float bevel = (0.061 - 0.040 * clamp(core.y, -0.6, 0.6)) * punch; // 下缘多留一线金色，产生版画的错色感。
	color = mix(color, cream.rgb * 1.12, 1.0 - smoothstep(-aa, aa, edge + bevel));
	vec2 glint_point = core - vec2(0.018, 0.012); // 比撞击星略偏前的亮墨落点。
	float glint = min(nib(glint_point, vec2(0.984, 0.178), -0.18, 0.28, 0.039),
		nib(glint_point, vec2(-0.178, 0.984), -0.11, 0.16, 0.032)); // 两笔交错，在星心留一小枚尖亮口。
	color = mix(color, vec3(1.32, 1.29, 1.17), 1.0 - smoothstep(-aa, aa, glint * punch));
	float slide = 0.22 * smoothstep(0.02, 0.94, progress); // 散笔从留白处向外移动。
	float trim = 0.10 * smoothstep(0.36, 1.0, progress); // 收笔时缩短尾部，留出尖端。
	float reach = slide + trim; // 各笔自己的起点半径叠加共同的外移和收尖。
	float lines = nib(p, vec2(0.979, 0.204), 0.54 + reach, 0.77 + slide, 0.037); // 沿来向的两条长短速度线。
	lines = min(lines, nib(p, vec2(0.889, 0.458), 0.48 + reach, 0.63 + slide, 0.024));
	lines = min(lines, nib(p, vec2(-0.512, 0.859), 0.49 + reach, 0.73 + slide, 0.032));
	lines = min(lines, nib(p, vec2(-0.915, 0.403), 0.53 + reach, 0.68 + slide, 0.019));
	lines = min(lines, nib(p, vec2(-0.856, -0.517), 0.39 + reach, 0.71 + slide, 0.039));
	lines = min(lines, nib(p, vec2(0.415, -0.910), 0.53 + reach, 0.76 + slide, 0.032));
	float line_alpha = (1.0 - smoothstep(-aa, aa, lines - 0.009)) * smoothstep(0.015, 0.15, progress) * (1.0 - smoothstep(0.55, 1.0, progress)); // 断开的散笔最后离场。
	vec3 line_color = mix(ink.rgb, cream.rgb, 1.0 - smoothstep(-aa, aa, lines + 0.005)); // 散笔也带细墨边，在亮底仍清楚。
	float alpha = core_alpha + line_alpha * (1.0 - core_alpha); // 两层墨迹依纸面覆盖关系合成。
	ALBEDO = (color * core_alpha + line_color * line_alpha * (1.0 - core_alpha)) / max(alpha, 0.0001);
	ALPHA = alpha;
}
