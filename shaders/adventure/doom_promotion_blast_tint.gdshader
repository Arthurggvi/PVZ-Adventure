// 给主爆飞屑和派生爆炸的现有绘制命令着色。颜色和透明度仍随原效果冷却、淡出。
shader_type canvas_item;
render_mode unshaded, blend_mix;

#include "res://shaders/adventure/doom_promotion_palette.gdshaderinc"

// 来自引爆毁灭菇的颜色，和同一爆心的烟云共用。
instance uniform vec4 promotion_dye : source_color = vec4(1.0);

void fragment() {
	vec4 source = COLOR; // 默认采样已包含贴图及绘制命令的颜色。
	COLOR = vec4(doom_blast_palette(source.rgb, promotion_dye.rgb), source.a);
}
