shader_type canvas_item;
render_mode unshaded;

// 和正式海滨 relight 使用同一套日周期输入。边带没有独立的窗灯、法线或时间线。
uniform bool extra_height = false;
uniform sampler2D harbor_edge : filter_linear, repeat_disable;
uniform vec3 light_direction = vec3(-0.45, 0.60, 0.66);
uniform vec3 ambient_rgb = vec3(0.76, 0.78, 0.80);
uniform vec3 key_rgb = vec3(0.30, 0.28, 0.25);
uniform vec3 water_tint = vec3(1.0);
uniform float saturation = 1.0;
uniform vec3 sky_top;
uniform vec3 sky_horizon;
uniform vec3 cloud_color;
uniform float sky_mix;
uniform float foreground_shade_strength;
uniform float distance_haze_strength;
uniform vec3 horizon_glow_color;
uniform float horizon_glow_strength;
uniform float horizon_glow_x;

void fragment() {
	// 图集中实际的拼合列，向内的少量区域负责树叶、云和水色的交接。
	float x = UV.x * 832.0;
	bool east = !extra_height && x > 436.0;
	float inside = east ? 496.0 - x : x - 338.0;
	float row = UV.y * 0.982 + 0.018 * smoothstep(0.80, 1.0, UV.y);
	bool canopy = extra_height && UV.y * 635.0 < 316.0;
	if (extra_height) {
		inside = canopy ? UV.y * 635.0 - 277.0 : 363.0 - UV.y * 635.0;
		row = UV.y;
	}
	vec2 point = vec2(UV.x, row);
	vec3 paint = texture(TEXTURE, point).rgb;
	float sky = east ? 1.0 - smoothstep(0.134, 0.139, row) : 0.0;
	if (canopy) {
		// 树冠上方的云使用画带自身的连续轮廓。沿原画第一行采样会把云端拖成方块。
		sky = smoothstep(0.48, 0.76, paint.b);
	}
	float water = east ? (1.0 - sky) * smoothstep(0.04, 0.27, paint.b - paint.r) * (1.0 - smoothstep(0.66, 0.76, row)) : 0.0;
	// 只让外海的笔触随波纹起伏，内侧的船仍由港口原始合成负责。
	float offshore = water * smoothstep(0.15, 0.28, row) * smoothstep(0.0, 80.0, -inside);
	point.y += offshore * 0.0014 * sin(80.0 * row + x * 0.03 + TIME * 1.4);
	paint = texture(TEXTURE, point).rgb;
	vec3 light = (ambient_rgb + key_rgb * max(0.0, normalize(light_direction).z)) / vec3(0.959, 0.965, 0.965);
	vec3 lit = pow(paint, vec3(2.2)) * light;
	float luminance = dot(lit, vec3(0.2126, 0.7152, 0.0722));
	lit = mix(vec3(luminance), lit, saturation) * mix(vec3(1.0), water_tint, water);
	lit *= 1.0 - foreground_shade_strength * (extra_height && !canopy ? 1.0 : smoothstep(0.56, 1.0, UV.y)) * (1.0 - water);
	float depth = 1.0 - smoothstep(0.10, 0.29, UV.y);
	lit = mix(lit, pow(sky_horizon, vec3(2.2)), water * depth * distance_haze_strength * 0.65);
	vec3 surface = pow(max(vec3(0.0), lit), vec3(1.0/2.2));
	// 按原画坐标继续天空水平散射与高度渐变。
	float altitude = canopy ? 0.0 : smoothstep(0.0, 0.1488, UV.y);
	float cloud = smoothstep(0.64, 0.85, paint.r);
	vec3 air = mix(mix(sky_top, sky_horizon, altitude), cloud_color, cloud * 0.9);
	float distance_x = (1.0 - inside / 1360.0 - horizon_glow_x) / 0.31;
	float glow = exp(-distance_x * distance_x) * smoothstep(0.12, 0.96, altitude);
	air = mix(air, horizon_glow_color, glow * horizon_glow_strength * (1.0 - cloud * 0.48));
	surface = mix(surface, air, sky * sky_mix);
	// 贴岸处的最终海色取自已有的城镇合成，保留时段、原水雾和短波，向外海渐变。
	if (east && row < 0.68) {
		// 重叠区逐像素对回原画，离开岸线逐渐引入外海笔触，避免铺开同一列颜色。
		float distance_out = max(0.0, -inside);
		float wave = 0.0011 * sin(247.0 * row - TIME + 0.069 * distance_out) * smoothstep(0.0, 17.0, distance_out);
		float sample_x = 1.0 - max(0.54, 1.23 * inside) / 1672.0;
		vec3 coast = texture(harbor_edge, vec2(sample_x, UV.y + wave)).rgb;
		float span = 37.0 + 8.0 * sin(59.0 * row) + 6.0 * sin(123.0 * row);
		float blend = 1.0 - smoothstep(-1.5, span, distance_out);
		surface = mix(surface, coast, blend * smoothstep(0.126, 0.137, row) * (1.0 - smoothstep(0.57, 0.68, row)));
	}
	float overlap = east ? mix(3.0, 42.0, max(sky, smoothstep(0.57, 0.68, row))) : mix(19.0, 90.0, smoothstep(0.56, 0.64, row));
	// 船尾、店铺轮廓和原有动态图层保留真实像素。
	float shrubs = east ? 0.0 : smoothstep(0.59, 0.66, row) * (1.0 - smoothstep(0.80, 0.91, row));
	float alpha = 1.0 - smoothstep(0.8 + 69.0 * shrubs, overlap, inside);
	if (extra_height) {
		alpha = 1.0 - smoothstep(1.0, canopy ? 22.0 : 36.0, inside);
	}
	COLOR = vec4(surface, alpha);
}
