shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// 四边形尺寸采用输入使用的逻辑像素，深度始终来自盆内锚点。
uniform vec2 pixel_extent = vec2(56.0, 58.0);
uniform vec2 clip_extent = vec2(0.0);
uniform float clip_lift = 0.0;
uniform float reveal : hint_range(0.0, 1.0) = 0.0;

// 暖白与薄荷色呼应家园面板，缺水时只强调图案内部的蓝绿。
uniform vec4 paper_top : source_color = vec4(1.0, 0.99, 0.91, 1.0);
uniform vec4 paper_bottom : source_color = vec4(0.77, 0.91, 0.83, 1.0);
uniform vec4 rim : source_color = vec4(0.26, 0.46, 0.42, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.09, 0.18, 0.16, 1.0);
uniform vec4 water_top : source_color = vec4(0.31, 0.75, 0.69, 1.0);
uniform vec4 water_bottom : source_color = vec4(0.09, 0.37, 0.44, 1.0);
uniform vec4 water_rim : source_color = vec4(0.15, 0.39, 0.40, 1.0);

void vertex() {
	// 面朝相机，只改屏幕平面的偏移。锚点的裁剪深度和透视分量原样送进光栅化。
	vec4 anchor = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	POSITION = anchor;
	POSITION.xy += VERTEX.xy * clip_extent * anchor.w * mix(0.90, 1.0, reveal);
	POSITION.y += clip_lift * anchor.w;
}

// [point] 在圆角矩形中心的局部位置，[half_size] 和 [radius] 都以逻辑像素计。
float rounded_pill(vec2 point, vec2 half_size, float radius) {
	vec2 edge = abs(point) - half_size + radius; // 距圆角起点的横纵距离。
	return length(max(edge, vec2(0.0))) + min(max(edge.x, edge.y), 0.0) - radius;
}

// 两端圆角与公切线构成自然尖端，口袋短尾和水滴共用此轮廓。
float taper(vec2 point, float base, float tip, float height) {
	vec2 p = vec2(abs(point.x), point.y); // 只计算右侧，再按竖轴镜像。
	float slope = (base - tip) / height; // 切线法向的纵向分量。
	float adjacent = sqrt(1.0 - slope * slope); // 切线法向的横向分量。
	float segment = dot(p, vec2(-slope, adjacent)); // 用公切线方向判断所在圆角段。
	if (segment < 0.0) {
		return length(p) - base;
	}
	if (segment > adjacent * height) {
		return length(p - vec2(0.0, height)) - tip;
	}
	return dot(p, vec2(adjacent, slope)) - base;
}

// [point] 为相对花盆锚点投影的像素偏移，正 Y 向下。
float bubble_distance(vec2 point) {
	float pill = rounded_pill(point - vec2(0.0, -4.0), vec2(22.0, 18.5), 16.0); // 浅色圆药签的主体。
	float tail = taper(point - vec2(0.0, 10.5), 7.0, 0.9, 11.0); // 短尾指向真实花盆。
	return min(pill, tail);
}

// [edge] 小于零在图形内，按当前实际屏幕像素平滑轮廓。
float mask_edge(float edge) {
	float span = max(0.33, 0.63 * fwidth(edge)); // 用户调高分辨率时保留细线。
	return 1.0 - smoothstep(-span, span, edge);
}

void fragment() {
	vec2 point = vec2(UV.x - 0.5, 0.5 - UV.y) * pixel_extent; // 三维网格的 V 轴翻为向下的屏幕逻辑像素。
	float edge = bubble_distance(point); // 主体与短尾共享外边沿。
	float paper_alpha = mask_edge(edge); // 保留纹章背后的常规深度检测。
	float fill = mask_edge(edge + 1.05); // 约一逻辑像素深绿色描边。
	float grade = smoothstep(-21.0, 22.0, point.y); // 上暖白、下薄荷。
	vec3 ink = mix(rim.rgb, mix(paper_top.rgb, paper_bottom.rgb, grade), fill); // 泡泡主体色。

	float drop = taper(vec2(point.x, -point.y), 8.0, 0.85, 13.5); // 水滴尖端向上。
	float drop_alpha = mask_edge(drop); // 图标的基本轮廓。
	float drop_fill = mask_edge(drop + 0.85); // 深蓝绿色细描边使图案在远景可辨。
	vec3 drop_ink = mix(water_rim.rgb, mix(water_top.rgb, water_bottom.rgb, smoothstep(-13.5, 8.0, point.y)), drop_fill); // 由滴尖渐变至底端。
	float shine = 1.0 - smoothstep(0.48, 1.15, length((point - vec2(-2.4, -0.9)) / vec2(1.65, 3.25))); // 一处克制的弧形反光。
	ink = mix(ink, mix(drop_ink, paper_top.rgb, shine * 0.76), drop_alpha);

	float shadow = (1.0 - smoothstep(-1.2, 2.6, bubble_distance(point - vec2(1.0, 2.6)))) * 0.34; // 软阴影也和锚点一起被墙面挡住。
	float shadow_alpha = shadow * (1.0 - paper_alpha); // 泡泡主体覆盖底层阴影。
	float alpha = paper_alpha + shadow_alpha; // 合成直通透明度，避免描边外出现黑边。
	ALBEDO = (ink * paper_alpha + shadow_color.rgb * shadow_alpha) / max(alpha, 0.0001);
	ALPHA = alpha * reveal;
}
