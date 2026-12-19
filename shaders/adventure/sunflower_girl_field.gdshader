shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// 运动、乘色与亮度来自批绘制的四边形，整个演出共用一张图集。
varying vec4 ink;

void vertex() {
	ink = COLOR;
}

void fragment() {
	vec4 stamp = texture(TEXTURE, UV); // 图集自带抗锯齿和透明羽化。
	float coverage = stamp.a * ink.a; // GDScript 时间轴只改变单个印记的强度。
	float prism = step(0.50, UV.x) * (1.0 - step(0.75, UV.x)) * (1.0 - step(0.50, UV.y)); // 棱镜保留实体的暗面。
	float warmth = smoothstep(0.16, 0.72, ink.r - ink.b); // 暖色墨层略微盖住草色，使金色留在明亮草地上。
	COLOR = vec4(stamp.rgb * ink.rgb * coverage, coverage * mix(0.105 + warmth * 0.30, 1.0, prism));
}
