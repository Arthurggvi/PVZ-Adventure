// 火树银花共用的一次透明绘制。丝带、银珠和烟羽各用一段 UV，不读取屏幕颜色。
shader_type canvas_item;
render_mode unshaded, blend_mix;

void fragment() {
	// 材质段索引分别对应丝带、银珠、散光和烟羽。
	float envelope = floor(UV.x * 0.5);
	// 两轴都还原为中心对称的 -1 至 1，丝带只读取横向轴。
	vec2 offset = vec2((UV.x - envelope * 2.0 - 0.25) * 4.0 - 1.0, UV.y * 2.0 - 1.0);
	// 暖白主火芯和偏冷的珠光由顶点各自染色。
	vec3 tint = COLOR.rgb;
	// 每个材质段提供不同的羽化遮罩。
	float opacity;
	if (envelope < 0.5) {
		// 金线包着窄暖白丝；暗铜薄边在草地和白栅栏上保留清楚的弧度。
		float cross_section = abs(offset.x);
		// 柔和的暖色中频层，日间仍可见。
		float filament = exp(-cross_section * cross_section * 10.5);
		// 主丝的高亮比外光细，避免整条金线白成一片。
		float hot = exp(-cross_section * cross_section * 104.0);
		// 最外侧只在高能段留下柔和的暗铜肩。
		float rim = (1.0 - smoothstep(0.48, 1.0, cross_section)) * 0.43;
		tint = mix(COLOR.rgb * vec3(0.34, 0.22, 0.24), COLOR.rgb, min(1.0, filament * 1.65));
		tint = mix(tint, vec3(1.0, 0.992, 0.895), hot * 0.78);
		opacity = max(rim, filament) * (1.0 - smoothstep(0.75, 1.0, cross_section));
	} else if (envelope < 1.5) {
		// 梨形银珠以一颗偏心的乳白高光和熔金轮廓形成体积。
		vec2 bead = vec2(offset.x - 0.05, offset.y * (1.10 - 0.14 * offset.x));
		// 贴近燃料的半径平方。
		float radius = dot(bead, bead);
		// 偏在流向前上侧的高光。
		vec2 glint = bead - vec2(0.18, -0.14);
		// 偏心高光很小，银点在日景中不会糊成白斑。
		float specular = exp(-dot(glint, glint) * 16.0);
		// 金线粒子外缘降到深褐，银线外缘仍保持微冷。
		tint = mix(COLOR.rgb * vec3(0.35, 0.27, 0.29), COLOR.rgb, 1.0 - smoothstep(0.15, 0.67, radius));
		tint = mix(tint, vec3(1.0, 0.997, 0.946), specular * 0.94);
		opacity = (1.0 - smoothstep(0.22, 0.96, radius)) * (0.45 + 0.55 * exp(-radius * 3.2));
	} else if (envelope < 2.5) {
		// 只在爆芯旁和脚边施加有限的散光，不铺整块发光底板。
		float radius = dot(offset, offset);
		// 外部较暖，中心保持入射火色。
		float hot = exp(-radius * 13.0);
		tint = mix(COLOR.rgb, vec3(1.0, 0.94, 0.73), hot * 0.65);
		opacity = exp(-radius * 3.4) * (1.0 - smoothstep(0.46, 1.0, radius));
	} else {
		// 三个不同方向的平滑卷纹打散烟羽的径向边缘。
		float rolls = 0.084 * sin(dot(offset, vec2(7.1, 9.3)))
			+ 0.063 * cos(dot(offset, vec2(-10.7, 3.7)))
			+ 0.042 * sin(dot(offset, vec2(13.4, -12.0)));
		// 每片烟羽的外部先退去，烟心也只保留半透明的反光。
		float radius = dot(offset, offset) + rolls;
		// 靠近光源的一侧透出暖灰，另一侧保留偏冷的烟色。
		float reflected = smoothstep(0.02, 0.98, offset.y - offset.x * 0.34 + rolls);
		tint = mix(COLOR.rgb, COLOR.rgb + vec3(0.27, 0.18, 0.125), reflected * 0.87);
		opacity = exp(-max(0.0, radius) * 2.1) * (1.0 - smoothstep(0.32, 0.94, radius));
	}
	COLOR = vec4(tint, min(1.0, opacity) * COLOR.a);
}
