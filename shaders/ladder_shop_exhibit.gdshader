// 展品位置固定，材质沿切面斜向揭开并保留原始透明边缘。
shader_type canvas_item;
render_mode unshaded;

uniform vec4 accent : source_color = vec4(0.79, 0.90, 1.0, 1.0); // 从货品的既有配色取光色。
uniform float reveal : hint_range(0.0, 1.0) = 1.0; // 换货时由空台推进至完整展品。
uniform float receipt : hint_range(0.0, 1.0) = 1.0; // 仅在成交后从左上角扫过一次暖光。

varying flat vec4 sweep; // 显影位置、显影光强、待机扫光位置与强度。
varying flat float paid_edge; // 成交高光在图片上的位置。

void vertex() {
	float rest = mod(TIME + 1.4, 6.6) / 1.7; // 约五秒留白后才再过一次光。
	sweep = vec4(mix(-0.20, 1.13, reveal), 1.0 - smoothstep(0.73, 0.98, reveal),
			mix(-0.18, 1.20, min(rest, 1.0)), rest < 1.0 ? smoothstep(0.84, 1.0, reveal) : 0.0);
	paid_edge = mix(-0.18, 1.22, receipt);
}

void fragment() {
	vec4 art = COLOR; // 默认采样已包含原始色调和透明度。
	if (art.a > 0.0 && (reveal < 1.0 || sweep.w > 0.0 || receipt < 1.0)) {
		float slant = dot(UV, vec2(0.76, 0.24)); // 切面依次经过斜向光带。
		float unveiled = smoothstep(-0.17, 0.04, sweep.x - slant); // 宽羽化保留轮廓。
		float entry = (1.0 - smoothstep(0.0, 0.15, abs(slant - sweep.x + 0.037))) * sweep.y; // 揭幕边缘靠内的高光。
		float idle = (1.0 - smoothstep(0.012, 0.125, abs(slant - sweep.z))) * sweep.w; // 静置时沿原始切面掠过。
		float paid = 1.0 - smoothstep(0.012, 0.18, abs(slant - paid_edge)); // 成交回光，在行程终点自然熄灭。
		float cool_amount = entry * 0.75 + idle * 0.56; // 两条冷光与原材质共同合成。
		if (cool_amount > 0.0 || paid > 0.0) {
			float luma = dot(art.rgb, vec3(0.2126, 0.7152, 0.0722)); // 亮切面多接光，暗切面保留层次。
			float facets = mix(0.25, 0.91, smoothstep(0.10, 0.79, luma)); // 晶石、金币和花盆共用同一光照权重。
			vec3 cool = mix(accent.rgb, vec3(0.97, 0.99, 1.0), 0.67); // 融合天光并保留各个货品色相。
			art.rgb = mix(art.rgb, cool, clamp(cool_amount * facets, 0.0, 0.86));
			art.rgb = mix(art.rgb, vec3(1.0, 0.85, 0.55), paid * facets * 0.58);
		}
		art.a *= unveiled;
	}
	COLOR = art;
}
