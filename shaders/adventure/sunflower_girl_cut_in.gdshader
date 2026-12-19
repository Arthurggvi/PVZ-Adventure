shader_type canvas_item;
render_mode unshaded;

// 这些参数由共用 Cut-in 时钟设置，专用幕布可复用相同的转场。
uniform vec4 accent : source_color = vec4(1.0, 0.68, 0.24, 1.0);
uniform float leading_edge = 1.36;
uniform float trailing_edge = 1.36;
uniform float blade_exit = 0.0;
uniform float dim = 0.0;
uniform float travel = 0.0;

// [x] 是距离中心线的带符号距离，[width] 给出明亮的中部宽度。
float filament(float x, float width) {
	return 1.0 - smoothstep(width, width + max(fwidth(x), 0.0006), abs(x));
}

void fragment() {
	vec2 p = UV - vec2(0.5); // 居中后让两道布边朝立绘微微抬升。
	float band_y = p.y + 0.148 * p.x; // 细线、布面与暗部的共同基线。
	float y = abs(band_y); // 对称的主布边在两侧同时收拢。
	float sweep = UV.x + 0.77 * p.y; // 先斜揭开，再向左翻折退出。
	float enter = smoothstep(leading_edge - 0.013, leading_edge + 0.012, sweep); // 第一条擦幕线。
	float leave = 1.0 - smoothstep(trailing_edge - 0.014, trailing_edge + 0.012, sweep); // 第二条擦幕线。
	float reveal = enter * leave; // 光织物随幕布边缘裁剪。
	float inside = 1.0 - smoothstep(0.218, 0.229, y); // 主布面柔化最后一小段边缘。
	float tilt = p.x * 1.28 - band_y * 0.66; // 光束从右上切过纹理，标题底保持暗哑。
	float backlight = exp(-5.9 * dot(vec2(p.x - 0.25, band_y * 1.9), vec2(p.x - 0.25, band_y * 1.9))); // 身后暖色面。
	float grain = smoothstep(0.27, 0.97, sin(tilt * 19.0 - travel * 0.62) * 0.67 + sin(tilt * 43.0 + travel * 0.47) * 0.33); // 两个宽窄不同的织纹。
	float shoulder = smoothstep(0.03, 0.46, UV.x - 0.30) * smoothstep(0.005, 0.216, y); // 阴影只在右侧和布面上下边抬亮。
	float bow = 0.037 * cos(p.x * 5.2 + travel * 0.40); // 主折线形成柔弯，收幕时回流。
	float fold_line = filament(y - 0.154 - bow, 0.00085) * shoulder; // 不穿过字形中心的缎面折线。
	float pleat = (1.0 - smoothstep(0.0, 0.066, abs(y - 0.190 + bow))) * shoulder; // 主折线下面留一层宽辉。
	float edge = filament(y - 0.226, 0.0011); // 细金边。
	float border = filament(y - 0.239, 0.00045) * 0.43; // 金边外侧保留一道较淡拉丝。
	float pin = pow(max(0.0, cos(UV.x * 11.0 + travel * 2.0)), 5.0); // 沿布边流动的短反光。
	float cutter = min(abs(sweep - leading_edge), abs(sweep - trailing_edge)); // 光束只在当前切口出现。
	float edge_light = (1.0 - smoothstep(0.009, 0.066, cutter)) * (1.0 - smoothstep(0.13, 0.27, y)); // 斜切口暖光。
	vec3 night = mix(vec3(0.018, 0.022, 0.038), accent.rgb * 0.117, 0.42); // 技能字图的裁光底色。
	vec3 pale = mix(accent.rgb, vec3(1.0, 0.96, 0.76), 0.63); // 细线为浅金到青白。
	vec3 panel = night + accent.rgb * (backlight * 0.137 + pleat * 0.23 + grain * shoulder * 0.19); // 主布面保留暗部。
	vec3 surface = panel + pale * (fold_line * 0.23 + (edge + border) * (0.42 + pin * 0.35) + edge_light * 0.42); // 反光随进退方向改变。
	float intact = 1.0 - smoothstep(0.0, 0.87, blade_exit) * (1.0 - smoothstep(blade_exit * 0.37, blade_exit * 0.39 + 0.007, abs(p.y + p.x * 0.72))); // 兼容同一资源配置的裂幕退场。
	float overlay = max(inside * 0.979, max(edge + border, edge_light * 0.89)) * reveal * intact; // 局部幕布仍允许上下看见战场。
	float opacity = overlay + dim * intact * (1.0 - overlay); // 未铺布的位置只短暂压暗。
	COLOR = vec4(mix(night, surface, overlay / max(opacity, 0.001)), opacity);
}
