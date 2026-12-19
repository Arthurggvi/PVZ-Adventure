// 缠绕水草的原画把眼光画在整张脸上，限定眼区再替换其中的红色。
shader_type canvas_item;

// 实战、卡面和图鉴共用材质，每株通过实例参数选择档位。
instance uniform vec4 eye_tint : source_color = vec4(1.0);
// 眨眼分件的原画尺寸及眼区独立于待机脸部。
instance uniform bool blink_overlay = false;
// 保留原动画透明度、受击色和环境调色。
varying vec4 sprite_tint;

// 在原图像素坐标中判断矩形，bounds 依次为左、上、右、下。
bool in_eye_window(vec2 point, vec4 bounds) {
	return point.x >= bounds.x && point.y >= bounds.y && point.x < bounds.z && point.y < bounds.w;
}

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV); // 原画的透明轮廓和明暗。
	vec2 point = UV / TEXTURE_PIXEL_SIZE; // 水面与水族馆脸部原图共用眼位。
	bool eye = in_eye_window(point, vec4(28.0, 43.0, 50.0, 61.0))
		|| (in_eye_window(point, vec4(56.0, 53.0, 73.0, 60.0))
			&& point.y >= 57.0 - (point.x - 56.0) * 0.26);
	if (blink_overlay) {
		float left_eye = texture(TEXTURE, vec2(8.5, 13.5) * TEXTURE_PIXEL_SIZE).r; // 半眨帧露出这枚红色眼光，全闭帧是暗眼睑。
		eye = left_eye > 0.70 && (in_eye_window(point, vec4(4.0, 9.0, 17.0, 20.0))
			|| in_eye_window(point, vec4(35.0, 14.0, 49.0, 20.0)));
	}
	if (eye) {
		float red = art.r - max(art.g, art.b); // 分离眼光、暗眼睑和附近水草。
		float pigment = smoothstep(0.11, 0.36, red) * smoothstep(0.36, 0.65, art.r);
		float shade = min(1.0, dot(art.rgb, vec3(0.55, 0.36, 0.09)) * 1.30); // 让眼部的亮边和渐暗轮廓仍由原画决定。
		art.rgb = mix(art.rgb, eye_tint.rgb * shade, pigment);
	}
	COLOR = art * sprite_tint;
}
