shader_type canvas_item;
render_mode unshaded;

// 塔底商店的水面只出现在固定拱窗内。
uniform bool shop_window = false;

varying vec4 paint_tint;

void vertex() {
	paint_tint = COLOR;
}

// 在会变化的位置合成原画及水面/云层；at 是原画 UV。
void fragment() {
	vec2 at = UV; // 水面遮罩和画窗原画使用同一套坐标。
	bool still = shop_window && (at.x <= 0.092 || at.x >= 0.383 || at.y <= 0.52 || at.y >= 0.641); // 拱窗外没有海浪。
	if (still) {
		COLOR = texture(TEXTURE, clamp(at, vec2(0.0), vec2(1.0))) * paint_tint;
	} else {
		// Sample the builtin texture directly in the fragment stage.
		// UV 区域以天梯原画为准。上部窄塔身与海面基座使用逐段加宽的保护区。
		float stone_width = 0.042 + 0.089 * smoothstep(0.27, 0.86, at.y);
		float sky_or_sea = smoothstep(stone_width - 0.008, stone_width + 0.036, abs(at.x - 0.39));
		float horizon = smoothstep(0.696, 0.872, at.y);
		vec2 foundation = (at - vec2(0.39, 0.82)) / vec2(0.179, 0.112);
		float rocks = 1.0 - smoothstep(0.79, 1.12, dot(foundation, foundation));
		float stone = (1.0 - sky_or_sea) * (1.0 - smoothstep(0.74, 0.90, at.y));
		float open_water = 1.0 - max(rocks, stone);
		if (shop_window) {
			// 只推动窗口里露出的海面，拱柱和展台跟随原画静止。
			horizon = smoothstep(0.52, 0.57, at.y) * (1.0 - smoothstep(0.62, 0.641, at.y));
			open_water = smoothstep(0.092, 0.112, at.x) * (1.0 - smoothstep(0.360, 0.383, at.x));
			sky_or_sea = 0.0;
		}
		float border = smoothstep(0.001, 0.033, min(min(at.x, 1.0 - at.x), min(at.y, 1.0 - at.y)));
		// 四条相位每小时刚好走完整周期，和引擎 TIME 回卷对齐。
		vec4 phase = TAU * fract((TIME / 3600.0) * vec4(940.0, 1467.0, 224.0, 166.0));
		// 前景两道不同波长的涌浪改变原画水纹的相位，远海地平线保持稳定。
		float swell = sin(dot(at, vec2(9.0, 49.0)) - phase.x);
		float ripple = sin(dot(at, vec2(-19.0, 109.0)) - phase.y);
		vec2 water_shift = vec2(0.0065 * swell + 0.0021 * ripple, 0.0042 * swell + 0.0014 * ripple);
		// 云纹沿塔身两侧缓慢舒展，不移动铜冠和石阶轮廓。
		float wind = sin(at.y * 9.0 - at.x * 4.0 + phase.z);
		float cloud = (1.0 - smoothstep(0.55, 0.70, at.y)) * sky_or_sea;
		vec2 cloud_shift = vec2(0.0115 * wind, 0.0038 * sin(at.x * 8.0 + at.y * 5.0 - phase.w));
		vec2 offset = border * (horizon * open_water * water_shift + cloud * cloud_shift);
		vec4 paint = texture(TEXTURE, clamp(at + offset, vec2(0.0), vec2(1.0)));
		float foam = smoothstep(0.49, 0.83, dot(paint.rgb, vec3(0.22, 0.60, 0.18)));
		paint.rgb *= 1.0 + foam * horizon * open_water * (0.032 * swell + 0.018 * ripple);
		COLOR = paint * paint_tint;
	}
}
