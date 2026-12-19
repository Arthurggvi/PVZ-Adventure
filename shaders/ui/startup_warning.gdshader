shader_type canvas_item;
render_mode unshaded;

// 与图鉴共用丑小狸的小图，所有光影固定在纸面，不随时间变化。
uniform sampler2D portrait : source_color, filter_linear, repeat_disable;
// 设计坐标下的肖像中心和内圈半径，与页面绘制的金线同步。
uniform vec3 cameo;

void fragment() {
	// 暗部留出一整块稳定的阅读区，右侧用收拢的幕布褶皱接住肖像。
	vec2 p = UV * vec2(1066.0, 600.0); // 纸面上的设计坐标。
	vec2 d = p - cameo.xy; // 相对于肖像中心的像素偏移。
	float radius = length(d); // 同心取景的径向距离。
	float halo = 1.0 - smoothstep(75.0, 475.0, radius); // 幕布受光范围。
	float pleat = (d.x + 0.15 * d.y) / (1.0 + UV.y * 0.72); // 从上往下逐渐放宽的褶纹。
	// 三种宽度叠出绒面明暗。
	float folds = 0.53 + 0.26 * sin(pleat * 0.094) + 0.13 * sin(pleat * 0.196 + 1.4)
			+ 0.08 * sin(pleat * 0.369);
	vec3 ink = vec3(0.065, 0.055, 0.073) + vec3(0.048, 0.022, 0.02) * (1.0 - UV.y); // 由上及下渐暗的墨色。
	ink += vec3(0.31, 0.061, 0.085) * halo * (0.26 + folds * 0.74);
	ink *= 1.0 - 0.47 * smoothstep(0.35, 0.75, length(UV - 0.5));

	// 一次采样保留双色头发与眼妆，压低纯白高光和圆框边沿的明度。
	if (radius < cameo.z + 1.0) {
		vec4 face = texture(portrait, d / (2.0 * cameo.z) + 0.5); // 原图含透明边。
		float value = dot(face.rgb, vec3(0.26, 0.65, 0.09)); // 暖色调的明度基准。
		vec3 print_color = mix(face.rgb, vec3(1.06, 0.90, 0.75) * value, 0.43); // 保留部分原画点色。
		print_color *= 1.0 - 0.43 * smoothstep(0.63, 1.0, radius / cameo.z);
		vec3 paper = mix(vec3(0.23, 0.105, 0.105), print_color, face.a); // 透明处露出暗红底衬。
		ink = mix(paper, ink, smoothstep(cameo.z - 0.6, cameo.z + 0.6, radius));
	}

	// 固定细粒消除暗色渐变断层，不使用屏幕拷贝或额外噪声纹理。
	float grain = fract(52.982 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	COLOR = vec4(ink + (grain - 0.5) * 0.022, 1.0);
}
