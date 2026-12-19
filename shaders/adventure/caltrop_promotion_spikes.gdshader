// 地刺的四枚活动刺整片染色，背部固定刺只在原图尖刺区域内染色。
shader_type canvas_item;

// 由精灵实例选择转职颜色，所有档位共用材质。
instance uniform vec4 spike_tint : source_color = vec4(1.0);
// 固定刺与褐色身体、表情共用一张贴图，需要限定染色范围。
instance uniform bool embedded_spikes = false;
// 保留原生动画透明度、受击颜色和环境调色。
varying vec4 sprite_tint;

// 原画像素坐标下，五组固定刺的范围延伸到刺根与身体相接的位置。
bool on_embedded_spike(vec2 p) {
	bool left_side = p.x < 12.0 && p.y < 27.8 - max(p.x - 6.0, 0.0) * 0.4;
	bool left_back = p.x >= 21.0 && p.x < 35.5 && p.y < 16.2 - max(p.x - 27.0, 0.0) * 0.4;
	bool center_back = p.x >= 48.0 && p.x < 60.5 && p.y < 13.2;
	bool right_back = p.x >= 70.5 && p.x < 80.0 && p.y < 17.5;
	bool right_side = p.x >= 84.0 && p.y < 25.0 + smoothstep(91.0, 93.0, p.x) * 2.2;
	return left_side || left_back || center_back || right_back || right_side;
}

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV); // 原图的明暗与透明轮廓。
	float coverage = 1.0; // 单独绘制的活动刺全部参与换色。
	if (embedded_spikes) {
		vec2 point = UV / TEXTURE_PIXEL_SIZE; // 固定刺在原图上的位置，不随动画形变漂移。
		coverage = on_embedded_spike(point) ? smoothstep(0.10, 0.31, art.b) : 0.0; // 用浅色刺面区分褐色刺根。
	}
	float light = dot(art.rgb, vec3(0.2126, 0.7152, 0.0722)); // 从原画取得阴影到尖端的明度。
	float gleam = 0.38 * smoothstep(0.70, 0.97, light); // 保留浅色尖端的高光。
	vec3 dyed = mix(spike_tint.rgb * min(light * 1.12, 1.0), vec3(light), gleam); // 新色随底图的明暗过渡。
	COLOR = vec4(mix(art.rgb, dyed, coverage), art.a) * sprite_tint;
}
