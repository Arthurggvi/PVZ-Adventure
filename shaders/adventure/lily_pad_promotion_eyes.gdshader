// 只重着色荷叶的黄色虹膜。眼睑、反光及叶片继续使用原有贴图。
shader_type canvas_item;

// 共用材质时，各株和各卡面仍可显示不同眼色。
instance uniform vec4 iris_tint : source_color = vec4(1.0);
// 眨眼贴图只覆盖两片眼睑，其中仍露出的虹膜也取同一眼色。
instance uniform bool blink_overlay = false;
// 保留原动画淡入、受击状态和环境调色。
varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV); // 原画的透明轮廓及光影。
	bool face = UV.x >= 0.59 && UV.x < 0.92 && UV.y >= 0.59 && UV.y < 0.80; // 限定待机原图包含两个眼睛的区域。
	if (face || blink_overlay) {
		float yellow = smoothstep(0.0, 0.11, art.r - 0.82 * art.g); // 分离黄色虹膜与绿色眼睑。
		float chroma = smoothstep(0.15, 0.35, min(art.r, art.g) - art.b); // 保留低饱和的边缘及眼部亮点。
		float pigment = yellow * chroma * (1.0 - smoothstep(0.48, 0.74, art.b)); // 亮面上仍有原画反光。
		float shade = min(1.0, dot(art.rgb, vec3(0.2126, 0.7152, 0.0722)) * 1.05); // 虹膜从暗边至亮部的原有层次。
		art.rgb = mix(art.rgb, iris_tint.rgb * shade, pigment);
	}
	COLOR = art * sprite_tint;
}
