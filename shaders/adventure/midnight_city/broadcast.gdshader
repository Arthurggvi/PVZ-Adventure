shader_type canvas_item;
render_mode unshaded;

// 单个 BackBufferCopy 在所有电视之前复制的原生战场；禁止为每块电视再复制。
uniform sampler2D stage_backbuffer : hint_screen_texture, repeat_disable, filter_linear;
// 拍摄区域在屏幕纹理中的归一化坐标：左、上、宽、高。
uniform vec4 capture_uv = vec4(0.21576, 0.46667, 0.67542, 0.53333);
// 拍摄矩形经过视口裁切后的真实像素尺寸，不能用归一化 UV 的宽高比代替。
uniform vec2 capture_pixel_size = vec2(720.0, 360.0);
// 所有 ColorRect 的本地设计尺寸；实际世界矩形的缩放由各自 MODEL_MATRIX 提供。
uniform vec2 panel_design_size = vec2(512.0, 288.0);
// 显示器的虚拟扫描线数；不建立额外渲染目标或读取 CPU 截图。
uniform float scanline_count = 180.0;
// 扫描线只作轻微显示器质感，避免掩盖真实植物与弹道。
uniform float scanline_strength : hint_range(0.0, 0.5) = 0.10;
// 将直播亮度收进雨夜环境，保留底图 LED 的局部发光层次。
uniform float exposure : hint_range(0.5, 2.0) = 0.90;
// 每块电视各自的世界宽高比，复用材质不会令不同尺寸的屏幕互相覆盖参数。
varying float panel_aspect;

// 从每个显示矩形的实际变换取得尺寸，不移动几何或改变所属建筑的挂点。
void vertex() {
	// 方向向量的 w 为 0，去掉平移，只保留本地设计矩形在世界中的轴长。
	vec2 world_width = (MODEL_MATRIX * vec4(panel_design_size.x, 0.0, 0.0, 0.0)).xy;
	// 高度轴同样独立计算，支持父节点的实际缩放与屏面旋转。
	vec2 world_height = (MODEL_MATRIX * vec4(0.0, panel_design_size.y, 0.0, 0.0)).xy;
	panel_aspect = max(length(world_width), 0.001) / max(length(world_height), 0.001);
}

// 战斗图像保持原比例居中，空余区域仅填暗边，不拉伸或裁掉画面内容。
void fragment() {
	// 当前像素在电视自身矩形内的位置，与世界中的电视位置无关。
	vec2 panel_uv = clamp(UV, vec2(0.0), vec2(1.0));
	// 实际可用的拍摄比例会随视口裁切变化，始终使用本帧像素尺寸。
	float source_aspect = max(capture_pixel_size.x, 1.0) / max(capture_pixel_size.y, 1.0);
	// 在屏幕 UV 中保留完整图像，较宽的屏留左右暗边，较窄的屏留上下暗边。
	vec2 fit_size = vec2(min(1.0, source_aspect / panel_aspect), min(1.0, panel_aspect / source_aspect));
	// 将居中的内容区域重新归一化为真实战场采样坐标。
	vec2 picture_uv = (panel_uv - (vec2(1.0) - fit_size) * 0.5) / fit_size;
	if (picture_uv.x < 0.0 || picture_uv.x > 1.0 || picture_uv.y < 0.0 || picture_uv.y > 1.0) {
		COLOR = vec4(0.012, 0.016, 0.021, 1.0);
	} else {
		// 只在内容区采样复制前的真实战场，暗边不读取任何旧画面。
		vec2 source_uv = capture_uv.xy + picture_uv * capture_uv.zw;
		// 不采样视口边界外的未定义像素；capture_uv 已由脚本裁剪。
		source_uv = clamp(source_uv, SCREEN_PIXEL_SIZE * 0.5, vec2(1.0) - SCREEN_PIXEL_SIZE * 0.5);
		// 每像素至多一次采样，兼容移动端 OpenGL，不依赖 HDR 或 mipmap。
		vec3 picture = textureLod(stage_backbuffer, source_uv, 0.0).rgb;
		// 温和提亮暗部，以便电视仍能看清夜景下的原生植物。
		picture = pow(max(picture, vec3(0.0)), vec3(0.92)) * exposure;
		// 扫描线跟随等比内容区，不受广告牌形状拉伸影响。
		float scanline = 1.0 - scanline_strength * (0.5 + 0.5 * sin(picture_uv.y * scanline_count * 6.2831853));
		// 慢速亮度漂移只作用于真实内容，不使用突发闪烁。
		float drift = 0.99 + 0.01 * sin(TIME * 1.4 + picture_uv.y * 8.0);
		// 极轻边缘衰减，保留画面中部的强光与色彩。
		vec2 centre_offset = picture_uv - vec2(0.5);
		// 以内容自身的边界计算衰减，暗边宽度不改变画面曝光。
		float edge_shading = 1.0 - dot(centre_offset, centre_offset) * 0.12;
		COLOR = vec4(clamp(picture * scanline * drift * edge_shading, vec3(0.0), vec3(1.0)), 1.0);
	}
}
