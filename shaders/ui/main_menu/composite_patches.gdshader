shader_type canvas_item;

// 图集和底图来自原生分辨率、同一颜色格式的视口；两者均无 mip 层。
uniform sampler2D patch_atlas : filter_linear, repeat_disable;
// 母图与图集的像素尺寸，用于保留整个显示四边形的纹素相位。
uniform vec2 canvas_pixels;
uniform vec2 atlas_pixels;
// 每块的母图首尾纹素中心，以及从母图到图集的整像素平移。
uniform vec4 patch_centers[4];
uniform vec2 patch_offsets[4];
// 分别保留母图宽、高的交替黑白单像素条，用原 UV 取得当前设备的硬件双线性权重。
uniform sampler2D phase_x : filter_linear, repeat_disable;
uniform sampler2D phase_y : filter_linear, repeat_disable;
// 遵从显示节点的有效过滤方式；默认显示与原四边形一样使用硬件线性过滤。
uniform bool nearest_display = false;
// 顶点阶段的颜色保留节点、父级及顶点的调制，尚未乘入底图。
varying vec4 art_modulate;

void vertex() {
	art_modulate = COLOR;
}

void fragment() {
	// 在原画边缘夹到首尾纹素中心，图集邻块不能参与边缘采样。
	vec2 point = clamp(UV * canvas_pixels, vec2(0.5), canvas_pixels - 0.5);
	int patch = -1; // 保护圈之外直接用全幅上游原有的 UV。
	for (int i = 0; i < 4; i++) { // 每个片元最多属于一块。
		vec4 bounds = patch_centers[i]; // 只有采样足迹完全落在本块内时才切换。
		if (all(greaterThanEqual(point, bounds.xy)) && all(lessThanEqual(point, bounds.zw))) {
			patch = i;
			break;
		}
	}
	vec4 sampled; // 分支只读取所需的纹理，沿用 CanvasItem 的默认混合和光照。
	if (patch < 0) {
		sampled = texture(TEXTURE, UV);
	} else {
		if (nearest_display) {
			ivec2 texel = ivec2(floor(point)) + ivec2(patch_offsets[patch]); // 先在母图选像素，避免平移舍入改变最近邻。
			sampled = texelFetch(patch_atlas, texel, 0);
		} else {
			vec2 cell = floor(point - 0.5); // 双线性足迹左上纹素的母图坐标。
			vec2 parity = mod(cell, vec2(2.0)); // 奇数纹素开头的斜坡从白到黑。
			vec2 weights = vec2(texture(phase_x, vec2(UV.x, 0.5)).r, texture(phase_y, vec2(0.5, UV.y)).r); // 原 UV 在黑白斜坡上的取值。
			vec2 fraction = mix(weights, vec2(1.0) - weights, parity); // 两轴从左上纹素到右下纹素的硬件权重。
			sampled = texture(patch_atlas, (cell + patch_offsets[patch] + vec2(0.5) + fraction) / atlas_pixels);
		}
	}
	COLOR = sampled * art_modulate;
}
