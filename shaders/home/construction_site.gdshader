shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

// 0 为地坪测绘或施工墨线，1 为布旗，2 为完工光纹。
uniform int layer = 0;
// 完整地块的宽与深，单位米。
uniform vec2 area = vec2(3.0, 4.0);
// 阁楼地块局部的楼梯净空中心与宽深。
uniform vec4 landing = vec4(0.0);
// 木料垛及工作台的地坪面中心。
uniform vec4 contact_points = vec4(0.0);
// 已开工时只在实体底板上叠加粉线。
uniform bool running = false;
// 当前图层在进出场动画中的可见度。
uniform float strength : hint_range(0.0, 1.0) = 0.0;
// 从地块边缘到中心的完工光纹进度。
uniform float ring_phase : hint_range(0.0, 1.0) = 0.0;

// 使用网格在地坪上的 XZ 坐标，避免贴图方向反转实际净空和遮光的位置。
varying vec2 sheet_position;

// 细线以当前像素宽度抗锯齿，缩远时保留线条面积而不增加亮度。
float ink_line(float distance_in_meters, float width) {
	float pixel = max(fwidth(distance_in_meters), 0.0005); // 屏幕像素在当前视角覆盖的米数。
	return (1.0 - smoothstep(max(0.0, width - pixel), width + pixel, distance_in_meters))
		* min(1.0, width / pixel);
}

// 在地坪纸上补充矮木托和台脚的遮光。
float contact_shadow(vec2 point, vec2 center) {
	vec2 distance_from_center = (point - center - vec2(0.034, 0.047)) * vec2(1.14, 1.9);
	return 1.0 - smoothstep(0.15, 0.59, length(distance_from_center));
}

void vertex() {
	sheet_position = VERTEX.xz;
	if (layer == 1) {
		float wave = TIME * 2.4 - UV.x * 4.2;
		VERTEX.z += (sin(wave) + 0.26 * sin(wave * 1.9)) * 0.048 * UV.x * UV.x;
		VERTEX.y += 0.033 * sin(wave - 0.7) * UV.x;
	}
}

void fragment() {
	vec2 point = sheet_position * area; // 以地块中心为原点的米制位置。
	vec2 edge = area * 0.5 - abs(point); // 到横纵两侧地块边缘的距离。
	float nearest_edge = min(edge.x, edge.y); // 最靠近相邻边界的一侧。
	if (layer == 1) {
		// 贴近旗杆的系绳、斜裁尾口和靛色压边随同布面变形。
		float cut = 0.15 * (1.0 - 2.0 * abs(UV.y - 0.5));
		float hem = min(min(UV.x, 1.0 - cut - UV.x), min(UV.y, 1.0 - UV.y));
		float mask = smoothstep(0.0, max(fwidth(hem), 0.002), hem);
		float piping = 1.0 - smoothstep(0.023, 0.066, hem);
		vec2 stamp = (UV - vec2(0.45, 0.48)) * vec2(1.70, 1.0);
		float roof = ink_line(abs(stamp.y + 0.06 - abs(stamp.x) * 0.82), 0.026)
			* (1.0 - smoothstep(0.21, 0.25, abs(stamp.x)));
		float sill = ink_line(abs(stamp.y - 0.24), 0.024)
			* (1.0 - smoothstep(0.17, 0.21, abs(stamp.x)));
		float shade = 0.92 + 0.08 * cos(TIME * 2.4 - UV.x * 4.2);
		vec3 cloth = mix(vec3(0.76, 0.37, 0.11), vec3(0.36, 0.15, 0.07), piping);
		ALBEDO = mix(cloth * shade, vec3(1.0, 0.83, 0.55), min(1.0, roof + sill) * 0.85);
		ALPHA = mask * strength;
	} else if (layer == 2) {
		// 顺着墙脚进入房间的单次柔和光纹，面积和亮度连续收敛。
		float inward = ring_phase * min(area.x, area.y) * 0.48;
		float distance_to_ring = abs(nearest_edge - inward);
		float halo = 1.0 - smoothstep(0.01, 0.26, distance_to_ring);
		float bright = ink_line(distance_to_ring, 0.021);
		ALBEDO = mix(vec3(0.97, 0.66, 0.29), vec3(1.0, 0.88, 0.59), bright);
		ALPHA = (halo * 0.20 + bright * 0.35) * strength * smoothstep(0.0, 0.03, nearest_edge);
	} else {
		// 量线、半米格与四个连贯角标以米计算，狭长地块保持相同的笔画宽度。
		vec2 cell = abs(fract(point / 0.5 + vec2(0.5)) - vec2(0.5)) * 0.5;
		float grid_distance = min(cell.x, cell.y);
		float grid = ink_line(grid_distance, 0.010) * smoothstep(0.16, 0.28, nearest_edge);
		float axis = ink_line(min(abs(point.x), abs(point.y)), 0.013)
			* smoothstep(0.17, 0.39, nearest_edge);
		float corner = 1.0 - smoothstep(0.31, 0.47, max(edge.x, edge.y));
		float trim = ink_line(abs(nearest_edge - 0.080), mix(0.012, 0.033, corner));
		float along_edge = edge.x < edge.y ? point.y : point.x;
		float dash = 1.0 - smoothstep(0.115, 0.151, abs(fract(along_edge * 2.0) - 0.5) * 0.5);
		float measure = ink_line(abs(nearest_edge - 0.19), 0.010) * dash;
		float tick = ink_line(abs(fract(along_edge * 2.0 + 0.5) - 0.5) * 0.5, 0.012)
			* (1.0 - smoothstep(0.055, 0.084, abs(nearest_edge - 0.19)));

		// 阁楼台阶出口保留斜纹净空，分出铺设地板与开口的施工位置。
		vec2 opening_edge = landing.zw * 0.5 - abs(point - landing.xy);
		float opening_distance = min(opening_edge.x, opening_edge.y);
		float opening = smoothstep(0.0, 0.035, opening_distance);
		float hatch = ink_line(abs(fract((point.x + point.y) * 4.0) - 0.5) * 0.25, 0.018);
		float opening_ink = opening * (0.14 + 0.42 * hatch);
		float line_weight = max(max(trim, tick * 0.68), opening_ink);
		float secondary = max(max(grid * 0.25, axis * 0.33), measure * 0.42);
		float center_light = 1.0 - smoothstep(0.06, 0.62, length(sheet_position - vec2(-0.06, 0.03)));
		float grain = 1.0 - smoothstep(0.008, 0.030, max(fwidth(point.x), fwidth(point.y)));
		float paper = sin(point.x * 91.0 + sin(point.y * 125.0)) * 0.010 * grain;
		vec3 cool_paper = mix(vec3(0.12, 0.24, 0.24), vec3(0.22, 0.37, 0.35), center_light);
		vec3 plan_color = mix(cool_paper + paper, vec3(0.58, 0.76, 0.67), secondary);
		plan_color = mix(plan_color, vec3(0.94, 0.83, 0.60), line_weight);
		vec3 site_ink = mix(vec3(0.44, 0.30, 0.16), vec3(0.95, 0.76, 0.47), line_weight);
		float plan_alpha = mix(0.65, 0.95, max(secondary, line_weight));
		float site_lines = max(secondary * 0.50, line_weight * 0.74);
		float shadow = max(contact_shadow(point, contact_points.xy), contact_shadow(point, contact_points.zw));
		ALBEDO = running ? mix(vec3(0.24, 0.18, 0.13), site_ink, smoothstep(0.0, 0.25, site_lines)) : plan_color;
		ALPHA = strength * smoothstep(0.0, 0.055, nearest_edge)
			* (running ? max(site_lines, shadow * 0.36) : plan_alpha);
	}
}
