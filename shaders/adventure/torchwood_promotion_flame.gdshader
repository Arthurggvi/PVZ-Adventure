shader_type canvas_item;
#include "res://shaders/adventure/wonderland/phase_mist.gdshaderinc"

// 四个热度色标分别对应暗焰、外焰、内焰和亮芯。
uniform vec4 flame_shadow : source_color;
uniform vec4 flame_outer : source_color;
uniform vec4 flame_inner : source_color;
uniform vec4 flame_core : source_color;
// 火星的原生淡入淡出和植株的状态色在调色后应用。
varying vec4 flame_modulate;

void vertex() {
	phase_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	flame_modulate = COLOR;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV); // 直接从原始火焰帧取样，沿用其透明边缘。
	float heat = dot(source.gb, vec2(0.72, 0.45)); // 分开原图的橙色外焰、黄焰和泛白亮芯。
	vec3 color = mix(flame_shadow.rgb, flame_outer.rgb, clamp((heat - 0.36) / 0.28, 0.0, 1.0));
	color = mix(color, flame_inner.rgb, clamp((heat - 0.64) / 0.15, 0.0, 1.0));
	color = mix(color, flame_core.rgb, clamp((heat - 0.79) / 0.21, 0.0, 1.0));
	COLOR = phase_surface(vec4(color, source.a) * flame_modulate, UV);
}
