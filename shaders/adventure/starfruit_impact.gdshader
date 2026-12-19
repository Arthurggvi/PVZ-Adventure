// 星弹在真实碰撞点收缩。此画布也画落星、转向与折射，保留普通画布命令的顶点和叠色。
shader_type canvas_item;

// 与着弹网格的 UV 标记和画布预算一致。
const float IMPACT_UV = 32.0;
// 共享每帧至多 72 条视觉收据，只有着弹、射程余光、闪光和转向会访问数组。
const int CAPACITY = 72;

// 每个表项的 RGB 为本局实际星色，第四个分量为该弹的尾迹像素长度。
uniform vec4 paint[12];
// 兼容渲染器的实例颜色会压缩精度。只用它传整数下标，角度和余辉按收据顺序以单精度上传。
uniform vec4 poses[CAPACITY];
// 画布内的落点和星身旋转轴，转角改存出射方向。
uniform vec4 frames[CAPACITY];

// 一条直线的四列四行包含中间实心部分和两侧透明端帽。
// slot 存列、行，axis 是方向，base 和 tip 为端点，width 为本帧画布宽度。
vec2 stroke(vec2 slot, vec2 axis, vec2 base, vec2 tip, float width) {
	// 厚线补偿与原生二维直线、星弹尾迹的轮廓一致。
	float solid = mix(width * 0.5, width - 0.625, clamp((width - 2.5) * 0.4, 0.0, 1.0));
	// 细线变窄时羽化也变窄。
	float soft = 1.25 * min(solid, 1.0);
	// 实心两列之间的半宽加外侧的抗锯齿边。
	float dx = (slot.x < 1.5 ? -1.0 : 1.0) * (solid * 0.5 + (abs(slot.x - 1.5) > 1.0 ? soft : 0.0));
	// 只有端帽才沿射线继续延伸。
	float dy = slot.y < 0.5 ? -soft : (slot.y > 2.5 ? soft : 0.0);
	return (slot.y < 1.5 ? base : tip) + axis * dy + vec2(axis.y, -axis.x) * dx;
}

// 转动 angle 弧度。原来的圆盘与冲击圈不跟随星身旋转。
vec2 direction(float angle) {
	return vec2(cos(angle), sin(angle));
}

// 从入射尾端 back 经转向点到出射尖端 front，采样第 t 处的二次曲线。
vec2 bend(vec2 back, vec2 front, float t) {
	return mix(back * (1.0 - t), front * t, t);
}

void vertex() {
	// 只有实例网格的 UV 第二轴带有标记。原画布上的其他顶点保持原状。
	if (UV.y == IMPACT_UV) {
		// 退场的完整轮廓先画两层拖尾，再画光晕和星身，最后画碎光与冲击圈。
		int part = int(UV.x);
		// 衰减、入射角或散射距离、当前半径或负值标记、配色编号。
		vec4 pose = poses[int(INSTANCE_CUSTOM.x)];
		// 画布内的落点与旋转或出射方向。
		vec4 origin = frames[int(INSTANCE_CUSTOM.x)];
		// 尚未消散的亮度系数。
		float fade = pose.x;
		// 沿入射方向的运动先快后慢。
		float ease = 1.0 - fade * fade;
		// 退场时用配色编号的符号区分自然失速与着弹。
		bool expires = pose.w < 0.0;
		// 颜色保持非预乘，统一由画布完成最终调制。
		vec4 ink = paint[int(expires ? -1.0 - pose.w : pose.w)];
		// 网格只存局部形状，变形后再加上原画布的落点。
		vec2 slot = VERTEX;
		if (pose.z < 0.0) {
			// 短光网格的前四到六段构成闪光与转向。
			bool turn = pose.z == -2.0;
			if (part < (turn ? 6 : 4)) {
				// 实心部分和透明边使用和退场相同的宽度补偿。
				float light = (abs(slot.x - 1.5) < 1.0 && abs(slot.y - 1.5) < 1.0) ? fade : 0.0;
				if (turn) {
					// 原来的六段曲线仍逐段保留端帽。
					vec2 back = -direction(pose.y) * 33.0;
					// 出射方向来自实际拐点。
					vec2 front = origin.zw * 29.0;
					// 起点沿曲线递进。
					vec2 start_point = bend(back, front, float(part) / 6.0);
					// 下一段的起点。
					vec2 end_point = bend(back, front, float(part + 1) / 6.0);
					// 相邻点越靠近，转向越急。
					vec2 path = end_point - start_point;
					VERTEX = stroke(slot, path / max(length(path), 0.00001), start_point, end_point, 2.3);
					COLOR *= vec4(ink.rgb, light * 0.58);
				} else {
					// 四片接触闪光沿半径扩散。
					vec2 ray = direction(float(part) * PI * 0.5 - PI * 0.5 + 0.22);
					VERTEX = stroke(slot, ray, ray * (pose.y * 0.53), ray * pose.y, 2.1);
					COLOR *= vec4(ink.rgb, light);
				}
			} else if (part >= 9) {
				// 短光的最后两圈为圆盘和外侧透明边。
				float radius = (turn ? 4.0 : 5.0 + pose.y * 0.47) - 0.3125;
				// 只有瞄准拐点使用白色高光。
				vec3 glow = turn ? mix(ink.rgb, vec3(1.0), 0.68) : ink.rgb;
				VERTEX = slot * (part == 9 ? radius : radius + 1.25);
				COLOR *= vec4(glow, part == 9 ? fade * (turn ? 0.84 : 0.22) : 0.0);
			} else {
				VERTEX = vec2(0.0);
				COLOR.a = 0.0;
			}
		} else if (expires && ((part >= 5 && part < 9) || part >= 12)) {
			// 自然失速只放三枚碎光，也没有冲击圈。
			VERTEX = vec2(0.0);
			COLOR.a = 0.0;
		} else if (part < 9) {
			// 直线与亮片共用端帽和透明边。
			float opacity = (abs(slot.x - 1.5) < 1.0 && abs(slot.y - 1.5) < 1.0) ? fade : 0.0;
			if (part < 2) {
				// 五种星色与原生星弹各自保留原有尾长。
				vec2 ray = direction(pose.y);
				// 尾端与消散中的星身一起收拢。第二层从首层的 43% 处开始。
				vec2 start_point = -ray * ((ink.a * fade * fade + (expires ? 13.0 * ease : 0.0)) * (part == 0 ? 1.0 : 0.57));
				VERTEX = stroke(slot, ray, start_point, vec2(0.0), (part == 0 ? 4.5 : 2.0) * fade);
				COLOR *= vec4(mix(ink.rgb, vec3(1.0), part == 0 ? 0.0 : 0.42), opacity * (part == 0 ? 0.31 : 0.78));
			} else {
				// 碎片的亮度及长度随出射角交错。
				float phase = float(part - 2) / (expires ? 2.0 : 6.0);
				// 每三片重复一次距离与亮度。
				float tooth = float((part - 2) % 3);
				// 自然失速时角度略窄。
				float spread = expires ? 0.91 : 1.27;
				// 亮片端点沿自身方向伸展。
				vec2 ray = direction(pose.y + mix(-spread, spread, phase));
				// 碰撞产生的最大扩散半径。
				float travel = (expires ? 16.0 : 36.0) * ease * (0.62 + tooth * 0.19);
				// 尾端随亮片褪色而收短。
				vec2 end_point = ray * (5.0 + travel);
				// 当前片的起点和终点。
				vec2 start_point = end_point - ray * min(travel + 2.0, (10.0 + 4.0 * phase) * fade);
				VERTEX = stroke(slot, ray, start_point, end_point, (2.4 + 1.4 * phase) * fade);
				COLOR *= vec4(mix(ink.rgb, vec3(1.0), 0.22 + 0.16 * tooth), opacity * 0.9);
			}
		} else if (part < 12) {
			// 原星身与圆形光晕同时消隐。
			float energy = expires ? fade : fade * fade * fade;
			if (pose.z == 0.0) {
				VERTEX = vec2(0.0);
				COLOR.a = 0.0;
			} else if (part == 11) {
				// 十个星角顶点沿用离场时的旋角。
				vec2 axis = origin.zw;
				VERTEX = (slot.x * axis + slot.y * vec2(-axis.y, axis.x)) * pose.z;
				COLOR *= vec4(mix(ink.rgb, vec3(1.0), 0.59), 0.9 * energy);
			} else {
				// 内圈比指定半径少四分之一羽化宽度，外圈比内圈多一整条。
				VERTEX = slot * (pose.z * 1.81 + (part == 9 ? -0.3125 : 0.9375));
				COLOR *= vec4(ink.rgb, part == 9 ? 0.27 * energy : 0.0);
			}
		} else {
			// 64 段冲击波，斜接补偿保持原内外缘的距离。
			float half_core = 0.45 * fade / cos(PI / 64.0);
			// 前两圈着色，后两圈只留边缘透明度。
			float radial = (part < 14 ? 1.0 : 3.5) * (part == 12 || part == 14 ? half_core : -half_core);
			VERTEX = slot * (6.0 + 15.0 * ease + radial);
			COLOR *= vec4(ink.rgb, part < 14 ? 0.42 * fade : 0.0);
		}
		VERTEX += origin.xy;
	}
}
