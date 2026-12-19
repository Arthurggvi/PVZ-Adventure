// 公共切入的时间驱动轮廓光，暂停和打断与幕布严格同步。
shader_type canvas_item;
render_mode unshaded;

uniform float age = 0.0; // 经过的秒数。
uniform int actor = 0; // 1 柯洛、2 莫伊、3 伊芙、4 米露。

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE; // 原图集的像素，定位相邻部件和下摆。
	vec4 paint = texture(TEXTURE, UV, -0.48); // 衣装颜色。
	float bottom = p.y + (p.x - 420.0) * 0.12; // 腰际沿原版斜幕收光。
	float edge = 1.0 - smoothstep(788.0, 973.0, bottom); // 在透出战场前柔化衣摆。
	if (actor == 1) {
		edge = 1.0; // 衣摆由键盘自然遮挡；最右侧不可采入相邻的键盘角。
		if (p.y > 830.0 && p.x > 878.0) edge = 0.0;
	} else if (actor == 2) {
		float phone = smoothstep(693.0, 728.0, p.x + 0.17 * (p.y - 894.0)); // 另一只手与手机必须保持不透明。
		edge = max(edge, max(phone * (1.0 - smoothstep(982.0, 1006.0, p.y)), 1.0 - smoothstep(848.0, 987.0, p.y)));
	} else if (actor == 4) {
		// 保留调色盘、持盘的手与衣袖。左侧画笔与发梢在图集中错行排列。
		float x = p.x - 526.0; // 顺着调色盘的椭圆下缘去掉画幅以外的围裙。
		float palette = max(1019.0 - 0.0011 * x * x, 945.0 + 30.0 * smoothstep(768.0, 869.0, p.x)); // 右侧保留肘部。
		edge = max(edge, smoothstep(401.0, 432.0, p.x) * (1.0 - smoothstep(palette - 5.0, palette + 1.0, p.y)));
		if (p.x > 910.0 && p.y < 270.0) edge = 0.0;
	}
	float band = exp(-abs(p.x + p.y * 0.4 - age * 2510.0 + 390.0) * 0.010); // 发丝边缘接住斜幕的光。
	paint.rgb += vec3(0.15, 0.115, 0.075) * band * smoothstep(0.18, 0.65, paint.r);
	paint.a *= edge;
	COLOR = paint;
}
