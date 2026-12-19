shader_type canvas_item;
#include "res://shaders/adventure/wonderland/phase_mist.gdshaderinc"

// 外光和亮芯取同一档配色。眨眼片的整张贴图都位于玻璃内。
uniform vec4 glass_tint : source_color;
uniform vec4 glass_core : source_color;
instance uniform bool blink_panel = false;
varying vec4 glass_modulate;

void vertex() {
	phase_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	glass_modulate = COLOR;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV); // 以原图而非植株状态色识别发光像素。
	float panes = smoothstep(0.261, 0.286, UV.y) * (1.0 - smoothstep(0.796, 0.819, UV.y));
	float glass = smoothstep(0.68, 0.89, source.r) * smoothstep(0.43, 0.57, source.g)
		* (blink_panel ? 1.0 : panes); // 木框和灯帽的原色从掩膜旁通过。
	float heat = smoothstep(0.48, 0.98, source.g); // 原来的深色斑点、金色边缘和泛白高光保持明暗差。
	float pearl = smoothstep(0.02, 0.91, source.b);
	vec3 rim = glass_tint.rgb * mix(0.63, 1.0, heat);
	vec3 emitted = mix(rim, glass_core.rgb, pearl);
	COLOR = phase_surface(vec4(mix(source.rgb, emitted, glass), source.a) * glass_modulate, UV);
}
