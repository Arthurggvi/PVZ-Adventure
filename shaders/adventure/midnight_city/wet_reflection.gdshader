shader_type canvas_item;
render_mode unshaded, blend_add;

// 母图路缘位置，反照从实际楼脚开始向道路延伸。
uniform float curb_uv = 0.391206;
// 连续运动时间，只控制很轻的水面扰动。
uniform float flow_time = 0.0;

void fragment() {
	// 反射采样仍使用所属街区的同一横坐标，相位不独立滚动。
	float ripple = sin(UV.y * 188.0 + flow_time * 0.7) * 0.0018 + sin(UV.y * 481.0 - flow_time * 0.3) * 0.0008;
	vec2 source_uv = vec2(UV.x + ripple, curb_uv * (1.0 - pow(UV.y, 0.72)));
	vec4 lit = texture(TEXTURE, source_uv) * 0.40;
	lit += texture(TEXTURE, source_uv + vec2(0.0022, 0.0)) * 0.22;
	lit += texture(TEXTURE, source_uv - vec2(0.0022, 0.0)) * 0.22;
	lit += texture(TEXTURE, source_uv + vec2(0.0052, 0.0)) * 0.08;
	lit += texture(TEXTURE, source_uv - vec2(0.0052, 0.0)) * 0.08;
	// 只保留实际灯窗的亮部，避免复制一座倒立的完整建筑。
	float luminance = dot(lit.rgb, vec3(0.2126, 0.7152, 0.0722));
	float highlight = smoothstep(0.16, 0.52, luminance);
	float broken = 0.60 + 0.24 * sin(UV.y * 223.0 + sin(UV.x * 67.0)) + 0.16 * sin(UV.y * 691.0);
	float fade = exp(-UV.y * 2.1) * (1.0 - smoothstep(0.78, 1.0, UV.y));
	COLOR = vec4(lit.rgb * 0.86, lit.a * highlight * fade * broken * 0.52);
}
