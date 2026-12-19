// 同一斜幕时间轴下的角色纹理。只在切入期间绘制，不抓取战场画面。
shader_type canvas_item;
render_mode unshaded;

uniform vec4 accent : source_color = vec4(1.0, 0.40, 0.35, 1.0);
uniform float leading_edge = 1.36;
uniform float trailing_edge = 1.36;
uniform float blade_exit = 0.0;
uniform float dim = 0.0;
uniform float travel = 0.0;
// 两个相邻编号取同一角色的主题，各自使用独立图案。
uniform int motif = 0;

float stripe(float value, float width) {
	return 1.0 - smoothstep(width, width + 0.018, abs(value));
}

float bands(float value, float width) {
	return stripe(fract(value + 0.5) - 0.5, width);
}

void fragment() {
	vec2 p = UV;
	float edge = p.x + (p.y - 0.5) * 0.47;
	float entering = smoothstep(leading_edge - 0.009, leading_edge + 0.013, edge);
	float leaving = 1.0 - smoothstep(trailing_edge - 0.014, trailing_edge + 0.01, edge);
	float slice = 1.0 - blade_exit;
	float screen_mask = min(entering, leaving) * slice;
	float cross_axis = (p.y - 0.49) + (p.x - 0.5) * 0.20;
	float midband = 1.0 - smoothstep(0.33, 0.395, abs(cross_axis));
	float grain = fract(sin(dot(floor(p * vec2(778.0, 442.0)), vec2(47.31, 91.7))) * 12783.575);
	vec2 center = (p - vec2(0.76, 0.49)) * vec2(1.77, 1.0);
	float radius = length(center);
	float phase = atan(center.y, center.x + 0.00001);
	float principle = 0.0;
	float secondary = 0.0;
	if (motif < 2) {
		// 金箔火纹与分叉火树。
		principle = bands(p.y * 10.0 + p.x * 3.0 + sin(p.x * 11.0 - travel) * 0.47, 0.042);
		secondary = motif == 0 ? bands(p.x * 19.0 - p.y * 10.0 + travel * 1.5, 0.014) :
			bands(radius * 12.0 - travel * 1.1, 0.018) * bands(phase * 1.6 + radius * 1.8, 0.12);
	} else if (motif < 4) {
		// 雨滴流向与邮戳、信封折角。
		principle = motif == 2 ? bands(p.x * 49.0 - p.y * 10.4, 0.028) *
			smoothstep(0.34, 0.84, fract(p.y * 9.0 + grain * 0.4 - travel * 2.7)) :
			bands(abs(p.x - 0.55) * 9.0 + p.y * 6.0, 0.021);
		secondary = bands(radius * 18.0 - travel * 0.58, 0.024);
	} else if (motif < 6) {
		// 半透海流与灯条声波/锚链。
		principle = bands(p.y * 10.0 + sin(p.x * 9.0 - travel * 1.3) * 0.34, 0.032);
		secondary = motif == 4 ? bands(radius * 16.0 - travel * 0.8, 0.017) :
			bands(p.x * 19.0 - p.y * 9.0, 0.068) * bands(p.y * 16.0 - travel, 0.27);
	} else if (motif < 8) {
		// 反走表盘和契约纸条的细棱。
		principle = bands(radius * 13.0 + travel * (motif == 6 ? 0.62 : -0.22), 0.021);
		secondary = motif == 6 ? bands(phase * 3.82 + travel * 0.41, 0.028) :
			bands(p.x * 13.0 - p.y * 5.0, 0.025) * bands(p.y * 15.0, 0.28);
	} else if (motif < 10) {
		// 展开的花瓣和向外旋落的薄片。
		principle = bands(radius * 10.0 + sin(phase * 5.0) * 0.73 - travel * 0.57, 0.034);
		secondary = bands(phase * 1.91 + radius * (motif == 8 ? 2.0 : -2.0), 0.025);
	} else if (motif < 12) {
		// 罗盘经纬与十字星定标。
		principle = bands(p.x * 21.0, 0.017) + bands(p.y * 11.0, 0.015);
		secondary = motif == 10 ? bands(radius * 15.0 - travel * 0.45, 0.019) :
			bands(phase * 1.91 + radius * 2.3 + travel * 0.3, 0.026);
	} else {
		// 冲锋枪痕与层叠猩红液面。
		principle = motif == 12 ? bands(p.x * 14.0 + p.y * 8.0 - travel * 1.4, 0.028) :
			bands(p.y * 8.0 + sin(p.x * 10.0 - travel * 2.0) * 0.39 - travel * 0.8, 0.071);
		secondary = bands(p.y * 21.0 - p.x * 7.0 - travel * 1.2, 0.016);
	}
	float rim = stripe(abs(cross_axis) - 0.375, 0.002);
	float sweep = stripe(edge - leading_edge - 0.016, 0.005);
	float halo = 1.0 - smoothstep(0.04, 0.54, radius);
	// 标题所在左半留出低对比度空区；立绘侧的高光和纹章一起展开。
	float detail = mix(0.24, 1.0, smoothstep(0.28, 0.78, p.x));
	vec3 ink = mix(vec3(0.023, 0.028, 0.06), accent.rgb, 0.08);
	vec3 material = mix(ink, accent.rgb, 0.13 + halo * 0.32);
	material += accent.rgb * (principle * 0.35 + secondary * 0.26) * detail;
	material += accent.rgb * ((grain - 0.5) * 0.07 + rim * 0.55 + sweep * 0.43);
	float paper = screen_mask * midband;
	float alpha = max(dim * 0.42, paper * 0.94);
	COLOR = vec4(mix(ink, material, paper), alpha);
}
