shader_type canvas_item;
#include "res://shaders/adventure/wonderland/phase_mist.gdshaderinc"

// 绷带裁片和原生蒜瓣使用相同的局部比例。
uniform sampler2D outfit_atlas : source_color, filter_linear, repeat_disable;
uniform vec4 wrap_region;
uniform bool dyed_crown = false;
varying vec4 skin_modulate;

void vertex() {
	phase_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	skin_modulate = COLOR;
}

void fragment() {
	vec4 skin = texture(TEXTURE, UV); // 破损贴图提供该阶段的透明轮廓和瓣间沟槽。
	float shade = dot(skin.rgb, vec3(0.31, 0.53, 0.16));
	float surface = smoothstep(0.08, 0.32, shade); // 原生暗边、咬痕和线条继续压住布面。
	vec3 color = skin.rgb;
	if (dyed_crown) {
		float crown = (1.0 - smoothstep(0.28, 0.50, UV.y)) * surface;
		float cream = smoothstep(0.015, 0.085, skin.g - skin.b);
		vec3 tint = mix(vec3(0.243, 0.079, 0.176), vec3(0.634, 0.192, 0.407), smoothstep(0.24, 0.70, shade));
		tint = mix(tint, vec3(0.956, 0.604, 0.78), smoothstep(0.70, 0.98, shade) * 0.82);
		color = mix(color, tint, crown * cream);
	}
	vec4 wrap = texture(outfit_atlas, wrap_region.xy + UV * wrap_region.zw);
	vec3 cloth = wrap.rgb * mix(0.60, 1.04, shade); // 让纱布跟随凸起蒜瓣的明暗。
	COLOR = phase_surface(vec4(mix(color, cloth, wrap.a * surface), skin.a) * skin_modulate, UV);
}
