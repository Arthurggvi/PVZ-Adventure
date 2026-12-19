shader_type canvas_item;
render_mode unshaded;

// 四周远景按岛屿、围栏和云层接回母图。原画中央的地标、地块与关卡保持原样。
uniform bool extra_height = false;
uniform sampler2D island : filter_linear, repeat_disable;
// 与本岛飘云共用图块，补足原背景顶端被裁切的半朵云。
uniform sampler2D distant_cloud : filter_linear, repeat_disable;

void fragment() {
	float x = UV.x * 850.0;
	bool east = x > 450.0;
	float inside = east ? 561.0 - x : x - 282.0;
	float y = UV.y * 1.042 - 0.042 * smoothstep(0.44, 1.0, UV.y);
	float arch = smoothstep(0.285, 0.356, y) * (1.0 - smoothstep(0.72, 0.83, y));
	float vegetation = smoothstep(0.25, 0.32, y) * (1.0 - smoothstep(0.77, 0.824, y));
	float antenna = smoothstep(0.05, 0.09, y) * (1.0 - smoothstep(0.26, 0.32, y));
	float range = east ? mix(mix(91.0, 19.0, arch), 8.0, antenna) : mix(45.0, 138.0, vegetation);
	float start = east ? 63.0 * smoothstep(0.86, 0.91, y) : vegetation * 97.0;
	float alpha = 1.0 - smoothstep(start, range, inside);
	vec3 paint = texture(TEXTURE, vec2(UV.x, y)).rgb;
	// 匹配原天空的高度渐变，保留画带云彩。
	vec3 sky = mix(vec3(0.25, 0.54, 0.86), vec3(0.49, 0.84, 1.0), smoothstep(0.0, 0.34, y));
	float blue = smoothstep(0.16, 0.48, paint.b - paint.r);
	paint = mix(paint, sky, (1.0 - smoothstep(0.16, 0.35, y)) * blue * 0.75);
	if (extra_height) {
		// 以清空后的蓝天做底，右侧保留城堡背后的远云。下方浪花避开岛礁与母图中的近景云角。
		float row = UV.y * 671.0;
		paint = texture(TEXTURE, UV).rgb;
		if (row < 271.0) {
			vec3 horizon = texture(island, vec2(min(UV.x, 0.67), 0.001)).rgb;
			// 天线后方的原云贴近画面顶沿，接缝处沿用原色，高处使用已经加载的云顶。
			vec2 cloud_uv = (vec2(UV.x * 1254.0, row) - vec2(857.0, 181.0)) / vec2(361.0, 128.0);
			vec4 cloud = texture(distant_cloud, cloud_uv);
			vec3 edge = texture(island, vec2(UV.x, min(abs(259.0 - row) / 1000.0, 0.016))).rgb;
			paint = mix(paint, horizon, smoothstep(136.0, 251.0, row));
			paint = mix(paint, mix(cloud.rgb, vec3(0.64, 0.82, 1.0), 0.57), cloud.a * 0.80);
			paint = mix(paint, edge, smoothstep(223.0, 259.0, row));
			alpha = 1.0 - smoothstep(1.0, 10.0, row - 259.0);
		} else {
			float side = smoothstep(0.29, 0.43, abs(UV.x - 0.5));
			float waterline = 391.0 - row;
			alpha = 1.0 - smoothstep(81.0 * side, mix(14.0, 108.0, side), waterline);
		}
	}
	COLOR = vec4(paint, alpha);
}
