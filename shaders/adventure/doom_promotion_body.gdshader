// 直接在原有动画分件上调色，沿用贴图的纹理、亮边与轮廓。
shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/adventure/doom_promotion_palette.gdshaderinc"

// 每株与卡面的染料独立，共用着色器材质。
instance uniform vec4 promotion_dye : source_color = vec4(1.0);
// 四转加强黑白反差，灰色仍随原图明暗连续变化。
instance uniform bool monochrome = false;
// 保存环境光、状态色和各动画分件的透明度。
varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV); // 取分件的原始颜色和边缘透明度。
	float value = dot(art.rgb, DOOM_LUMA); // 菌盖体积、描边和柄部明暗的基准。
	float red = art.r - max(art.g, art.b); // 原画中发光的红色眼裂和暗红色纹路。
	float glow = smoothstep(0.10, 0.66, red) * smoothstep(0.18, 0.67, art.r); // 微弱红影不会被误提成亮纹。
	if (monochrome) {
		value = mix(value, smoothstep(0.0, 1.0, value), 0.76);
		value = mix(value, 1.0, 0.52 * smoothstep(0.40, 0.80, value));
	}
	value = mix(value, 1.0, glow * (monochrome ? 0.77 : 0.57));
	COLOR = vec4(doom_dye_at_value(value, promotion_dye.rgb, 0.61), art.a) * sprite_tint;
}
