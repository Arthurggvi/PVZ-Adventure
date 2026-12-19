// 星图绘制的屏缘极光与星链。所有亮度从真实剩余时长和命中回执输入。
shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform vec2 view_size = vec2(1066.0, 600.0); // 逻辑视口尺寸，保证宽屏与手机的边缘宽度相近。
uniform float presence : hint_range(0.0, 1.0) = 0.0; // 开幕与收幕共用的可见包络。
uniform float energy : hint_range(0.0, 1.0) = 0.0; // 待命微亮，计时中由实际剩余时间决定。
uniform float reserve : hint_range(0.0, 1.0) = 1.0; // 真实倒计时的剩余比例。
uniform float running : hint_range(0.0, 1.0) = 0.0; // 首次实际接触前不显示放电进度。
uniform float phase = 0.0; // 暂停时冻结的演出秒。
uniform float surge : hint_range(0.0, 1.0) = 0.0; // 真实命中产生的短暂边缘流光。

// 求 [p] 到线段 [a]、[b] 的距离，角落星链与准星使用同一抗锯齿宽度。
float segment_dist(vec2 p, vec2 a, vec2 b) {
	vec2 axis = b - a; // 星链的局部方向和长度。
	float t = clamp(dot(p - a, axis) / dot(axis, axis), 0.0, 1.0); // 段上最近位置。
	return length(p - a - axis * t);
}

// 在星图上画白核与沿两轴展宽的尖芒，保留明亮的恒星轮廓。
float star_shape(vec2 p, float radius) {
	vec2 q = abs(p) / radius; // 点星光芒的归一化距离。
	float ray_x = (1.0 - smoothstep(0.04, 0.20, q.y)) * (1.0 - smoothstep(0.02, 1.0, q.x));
	float ray_y = (1.0 - smoothstep(0.04, 0.21, q.x)) * (1.0 - smoothstep(0.02, 1.0, q.y));
	float core = 1.0 - smoothstep(0.09, 0.32, q.x + q.y);
	return max(core, max(ray_x, ray_y));
}

// 从左上开始顺时针计算边界进度，四边的流光在转角处自然相接。
float perimeter(vec2 uv, vec2 aspect, vec2 margin) {
	float outline = 2.0 * (aspect.x + aspect.y); // 四边实际相对长度。
	if (margin.y <= margin.x) {
		if (uv.y < 0.5) {
			return uv.x * aspect.x / outline;
		}
		return (aspect.x * (2.0 - uv.x) + aspect.y) / outline;
	}
	if (uv.x >= 0.5) {
		return (aspect.x + uv.y * aspect.y) / outline;
	}
	return (2.0 * aspect.x + (2.0 - uv.y) * aspect.y) / outline;
}

void fragment() {
	float short_edge = min(view_size.x, view_size.y); // 距离以短边为一，不随长宽拉伸。
	vec2 aspect = view_size / max(short_edge, 1.0);
	vec2 margin = min(UV, vec2(1.0) - UV) * aspect; // 镜像后的边缘距离。
	float rim = min(margin.x, margin.y);
	if (rim > 0.177) {
		COLOR = vec4(0.0);
	} else {
		float around = perimeter(UV, aspect, margin); // 同一条外周的顺时针流动。
		float power = clamp(energy + surge * (0.13 + energy * 0.15), 0.0, 1.0);
		float width = mix(0.037, 0.124, power);
		float taper = 1.0 - smoothstep(0.026, 0.17, rim);
		float ee = 1.0 / max(short_edge, 1.0); // 一个逻辑像素宽的抗锯齿带。

		// 宽而柔的靛蓝暗角托住明亮边缘，每条边的主流带持续扭动。
		float u = around * 6.2831853;
		float wind = sin(u * 9.0 - phase * 3.2 + sin(u * 3.0 + phase * 1.4) * 0.73);
		float wisps = sin(u * 22.0 + phase * 4.0 - rim * 62.0);
		float stream = width * (0.44 + 0.14 * wind + 0.09 * wisps);
		float main_veil = 1.0 - smoothstep(width * 0.38, width * 1.18, rim);
		float outer_veil = exp(-rim / (width * 0.69));
		float river = 1.0 - smoothstep(0.0, width * 0.48, abs(rim - stream));
		float main_ribbon = 1.0 - smoothstep(ee, width * 0.23, abs(rim - stream));
		float lining = 1.0 - smoothstep(ee * 0.70, ee * 2.2, abs(rim - stream + width * 0.13));
		float arc_ribbon = 1.0 - smoothstep(ee, width * 0.30, abs(rim - stream * 0.47));
		float run = abs(fract(around - phase * 0.40 + 0.5) - 0.5);
		float chase = (1.0 - smoothstep(0.024, 0.16, run)) * surge; // 首刀会从蓝边甩出一圈白蓝快光。

		// 正式计时后，近边缘的细星轨随剩余比例收短，同时整体光带变细、变暗。
		float circuit = 1.0 - smoothstep(reserve - 0.012, reserve + 0.006, around);
		float track = (1.0 - smoothstep(ee, ee * 2.75, abs(rim - (0.012 + width * 0.19))));
		track *= mix(0.17, 0.11 + 0.75 * circuit, running);
		float curve_wake = 1.0 - smoothstep(0.05, 0.95, abs(wind + wisps * 0.2));
		float crest = (lining * 0.56 + arc_ribbon * 0.42 + track * 0.33 + main_ribbon * 0.15)
			* (0.35 + power * 0.63) + chase * (0.30 + main_ribbon * 0.49);

		// 四角织出不等臂的星链。只有接近角落才运行几何，屏幕中心保持透明。
		float thread = 0.0;
		float stars = 0.0;
		float star_haze = 0.0;
		if (margin.x < 0.224 && margin.y < 0.224) {
			vec2 local = margin; // 对角轮换长边方向，像同一环的不同天图位置。
			if ((UV.x < 0.5) != (UV.y < 0.5)) {
				local = local.yx;
			}
			vec2 a = vec2(0.026, 0.050); // 角轴短端。
			vec2 b = vec2(0.084, 0.036); // 连向横臂的折点。
			vec2 c = vec2(0.063, 0.089); // 较大的主星点。
			vec2 d = vec2(0.023, 0.163); // 暗角的长臂。
			vec2 e = vec2(0.162, 0.018); // 散向边沿的小星点。
			float chain = min(min(segment_dist(local, a, c), segment_dist(local, b, c)),
				min(segment_dist(local, c, d), segment_dist(local, b, e)));
			thread = 1.0 - smoothstep(ee * 0.40, ee * 1.60, chain);
			stars = max(max(star_shape(local - a, 0.013), star_shape(local - b, 0.010)),
				max(star_shape(local - c, 0.018), max(star_shape(local - d, 0.013), star_shape(local - e, 0.009))));
			float star_dist = min(length(local - c), min(length(local - a), length(local - d)));
			star_haze = 1.0 - smoothstep(0.001, 0.029, star_dist);
		}

		// 星砂只在外圈流动，避免把战场中央变成整屏蓝色滤镜。
		float speck_coord = (around - phase * 0.018) * 153.0;
		float hash_value = fract(sin(floor(speck_coord) * 47.78 + 29.71) * 9173.81);
		float speck_rim = width * (0.22 + 0.65 * hash_value);
		float specks = (1.0 - smoothstep(0.018, 0.13, abs(fract(speck_coord) - 0.5)))
			* (1.0 - smoothstep(ee * 0.41, ee * 1.8, abs(rim - speck_rim)))
			* smoothstep(0.52, 0.90, hash_value);

		vec3 midnight = vec3(0.029, 0.037, 0.125); // 靛青外框。
		vec3 blue = vec3(0.12, 0.34, 0.93); // 极光主体。
		vec3 cyan = vec3(0.35, 0.84, 1.0); // 折线星轨。
		vec3 white = vec3(0.84, 0.95, 1.0); // 命中峰与星心。
		vec3 violet = vec3(0.32, 0.20, 0.76); // 冷蓝背面的一层紫。
		float star_power = (0.38 + 0.62 * power) * (0.86 + 0.14 * sin(phase * 5.2 - u * 6.0));
		vec3 vivid = mix(violet, blue, 0.48 + 0.30 * wind);
		vec3 ink = mix(midnight, vivid, clamp(outer_veil * 0.36 + river * (0.49 + curve_wake * 0.16), 0.0, 1.0));
		ink = mix(ink, cyan, clamp(crest + thread * star_power * 0.53 + star_haze * 0.41, 0.0, 1.0));
		ink = mix(ink, white, clamp(stars * star_power + lining * chase * 0.69 + specks * 0.53, 0.0, 1.0));
		float mask = (main_veil * (0.18 + 0.58 * power) + outer_veil * 0.16 + crest * 0.26) * taper;
		float star_mask = (stars * 0.85 + thread * 0.39 + star_haze * 0.24 + specks * 0.34) * star_power;
		COLOR = vec4(ink, min(0.93, mask + star_mask) * presence);
	}
}
