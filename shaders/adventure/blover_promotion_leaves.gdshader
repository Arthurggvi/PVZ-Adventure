shader_type canvas_item;
#include "res://shaders/adventure/wonderland/phase_mist.gdshaderinc"

// 原画叶肉各深浅对应的颜料，共用原画的墨线和透明轮廓。
uniform vec4 leaf_shadow : source_color;
uniform vec4 leaf_mid : source_color;
uniform vec4 leaf_light : source_color;
// 保留原生动画的淡入淡出、受击色和环境调色。
varying vec4 leaf_modulate;

void vertex() {
	phase_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	leaf_modulate = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV); // 三片叶子共用同一张原画。
	float shade = art.g; // 绿色通道记录叶根暗部、叶脉和高光。
	vec3 color = mix(art.rgb, leaf_shadow.rgb, smoothstep(0.075, 0.21, shade));
	color = mix(color, leaf_mid.rgb, clamp((shade - 0.21) / 0.23, 0.0, 1.0));
	color = mix(color, leaf_light.rgb, clamp((shade - 0.44) / 0.39, 0.0, 1.0));
	COLOR = phase_surface(vec4(color, art.a) * leaf_modulate, UV);
}
