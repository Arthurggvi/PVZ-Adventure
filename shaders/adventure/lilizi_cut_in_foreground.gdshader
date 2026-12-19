// 扫描道只在入场和退场错帧，原立绘和字图在停留段完整可读。
shader_type canvas_item;
render_mode unshaded;

// 共用 Cut-in 的演出时间，单位为实际秒。
uniform float elapsed = 0.0;

// 顶点颜色包含共用入退场透明度，与采样后的像素重新相乘。
varying vec4 layer_color;

void vertex() {
	layer_color = COLOR;
}

// [source] 是原图，[point] 是横向错位后的 UV，超出图边保持透明。
float row_coverage(vec2 point) {
	return step(0.0, point.x) * (1.0 - step(1.0, point.x));
}

void fragment() {
	float entry = smoothstep(0.025, 0.11, elapsed) * (1.0 - smoothstep(0.20, 0.38, elapsed)); // 入场故障快速收净。
	float exit = smoothstep(0.77, 0.88, elapsed) * (1.0 - smoothstep(1.04, 1.15, elapsed)); // 收幕时错帧向反方向退去。
	float intensity = entry + exit; // 两个故障窗口互不重叠。
	vec4 pixel = COLOR; // 稳定段沿用 Godot 原本的一次纹理采样和透明度。
	if (intensity > 0.001) {
		float row = floor(UV.y * 27.0); // 标题与立绘各自按纹理高度划分扫描道。
		float key = row + 31.0 * floor(elapsed * 13.0); // 离散节拍防止连续抖动。
		float pattern = fract(fract(key * 0.1031) * (key + 33.19)); // 为每行选定固定偏移。
		float band = step(0.44, pattern) * (1.0 - step(0.72, fract(UV.y * 27.0))); // 留出完整的原像素区域。
		float drift = (pattern - 0.60) * 0.17 * (entry - exit) * band; // 入退场沿相反方向错位。
		vec2 position = UV + vec2(drift, 0.0); // 先定位主图，再叠两条短色边。
		vec4 base = (texture(TEXTURE, position) * row_coverage(position)); // 原图保持原有色彩。
		float offset = (0.005 + 0.016 * pattern) * intensity * band; // 色边只出现在断开的扫描道。
		float mint = (texture(TEXTURE, position + vec2(offset, 0.0)).a * row_coverage(position + vec2(offset, 0.0))) * 0.72 * band * intensity; // 取原图轮廓。
		float rose = (texture(TEXTURE, position - vec2(offset, 0.0)).a * row_coverage(position - vec2(offset, 0.0))) * 0.64 * band * intensity; // 另一侧偏色。
		float ghost_alpha = max(mint, rose) * (1.0 - base.a); // 色边只补在主像素背后。
		vec3 ghost = mix(vec3(0.99, 0.36, 0.65), vec3(0.39, 1.0, 0.83), mint / max(mint + rose, 0.001)); // 按两种光边权重混合。
		float alpha = base.a + ghost_alpha; // 输出使用与共用画布一致的直通透明度。
		pixel = vec4((base.rgb * base.a + ghost * ghost_alpha) / max(alpha, 0.001), alpha) * layer_color;
	}
	COLOR = pixel;
}
