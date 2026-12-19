shader_type canvas_item;
render_mode unshaded;

void fragment() {
	// 沿用唯一遮幕的透明度，两端精确匹配原色，源与目标的等待帧可以直接交接。
	float shade = COLOR.a;
	float passage = 4.0 * shade * (1.0 - shade);
	// 低频弧线模拟从海面卷起的雾，细波只打散雾缘。
	float shore = UV.y + 0.17 * (UV.x - 0.5)
		+ 0.046 * sin(UV.x * 9.0 + UV.y * 4.5)
		+ 0.019 * sin(UV.x * 28.0 - UV.y * 8.0);
	float edge = mix(1.26, -0.25, shade);
	float depth = smoothstep(edge - 0.22, edge + 0.15, shore);
	float rim = 1.0 - smoothstep(0.035, 0.38, abs(shore - edge));
	float opacity = mix(shade, depth, 0.82 * passage);
	vec3 lit_fog = mix(vec3(0.25, 0.42, 0.39), vec3(0.51, 0.53, 0.42),
		(1.0 - smoothstep(0.08, 0.78, UV.x)) * 0.48);
	COLOR = vec4(mix(COLOR.rgb, lit_fog, passage * rim * 0.56), opacity);
}
