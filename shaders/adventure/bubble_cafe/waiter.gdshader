// 切入人物的头与围裙共用图集。材质随公共切入停止，不读取全局时间。
shader_type canvas_item;
render_mode unshaded;
uniform float age; // 开幕后的秒数。

varying vec4 tint; // 部件自身调色，整组透明度在合成后统一应用。

void vertex() {
	tint = COLOR;
}

// 让上眼睑沿原画眼角收拢。eye.x 在两眼角处取 ±1，eye.y 以睫毛弦线为零，向下为正。
vec3 eyelid(vec3 paint, vec2 eye, float closed) {
	float span = max(0.0, 1.0 - eye.x * eye.x); // 两端收尖。
	float arch = sqrt(span); // 眼睑的弓形。
	float edge = mix(-0.75, 0.59, closed) * arch; // 上睑下落到睫毛交叠处。
	float patch = smoothstep(-1.33, -0.94, eye.y) * (1.0 - smoothstep(0.77, 1.10, eye.y)); // 避开眉毛与面颊。
	patch *= (1.0 - smoothstep(0.87, 1.09, abs(eye.x))) * smoothstep(0.0, 0.42, closed);
	vec3 skin = mix(vec3(0.93, 0.66, 0.59), vec3(1.0, 0.85, 0.74), smoothstep(-1.0, 0.61, eye.y)); // 眼皮在刘海下的暖影。
	float lid = 1.0 - smoothstep(edge - 0.04, edge + 0.11, eye.y); // 仅覆盖上睑扫过的位置。
	float lash = 1.0 - smoothstep(0.08, 0.29, abs(eye.y - edge) / max(0.12, arch)); // 细棕睫毛。
	vec3 base = mix(paint, skin, patch * max(lid, smoothstep(0.77, 1.0, closed))); // 合眼时消去下眼白。
	return mix(base, vec3(0.18, 0.063, 0.044), patch * lash);
}

void fragment() {
	vec2 p = UV / TEXTURE_PIXEL_SIZE; // 部件原画坐标。
	vec4 paint = texture(TEXTURE, UV, -0.62); // 缩小时保留瞳孔与睫毛的细线。
	if (p.x > 964.0) {
		float hem = p.y + (p.x - 1230.0) * 0.12; // 让围裙沿茶浪斜面隐去。
		paint.a *= 1.0 - smoothstep(605.0, 794.0, hem);
	} else {
		// 头像右下方邻接围裙系带，去掉相邻部件的边缘。
		if (p.y > 702.0 && p.x > 900.0) {
			paint.a = 0.0;
		}
		float blink = smoothstep(0.744, 0.797, age) - smoothstep(0.821, 0.895, age); // 收壶时短促眨眼。
		if (blink > 0.0 && p.y > 590.0 && p.y < 770.0) {
			vec2 near_eye = vec2((p.x - 509.0) / 79.0, (p.y - 711.0 + 0.24 * (p.x - 509.0)) / 49.0); // 靠近镜头的一侧。
			vec2 far_eye = vec2((p.x - 716.0 + 0.43 * (p.y - 653.0)) / 34.0, (p.y - 653.0 + 0.90 * (p.x - 716.0)) / 48.0); // 另一侧受透视压缩。
			paint.rgb = eyelid(paint.rgb, near_eye, blink);
			paint.rgb = eyelid(paint.rgb, far_eye, blink);
		}
		float streak = exp(-abs(p.x + 0.28 * p.y - age * 2270.0 + 165.0) * 0.009); // 掠过发卷的金色反光。
		paint.rgb += streak * vec3(0.19, 0.14, 0.07) * (1.0 - smoothstep(450.0, 630.0, p.y));
	}
	COLOR = paint * tint;
}
