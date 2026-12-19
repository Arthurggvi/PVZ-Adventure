shader_type canvas_item;
#include "res://shaders/adventure/torchwood_heat.gdshaderinc"
#include "res://shaders/adventure/wonderland/phase_mist.gdshaderinc"

// 色标替换粉红至紫红的原画颜料，保留亮点、叶片、金尖和近黑轮廓。
uniform vec4 petal_shadow : source_color;
uniform vec4 petal_mid : source_color;
uniform vec4 petal_light : source_color;
varying vec4 petal_modulate;

void vertex() {
	phase_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	petal_modulate = COLOR; // 原动画的淡入淡出与凝冰乘色。
}

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float shade = dot(art.rgb, vec3(0.34, 0.45, 0.21));
	float petal = smoothstep(-0.005, 0.066, art.b - art.g)
		* smoothstep(0.025, 0.115, max(art.r, art.b) - art.g)
		* smoothstep(0.055, 0.17, shade);
	float low = min(shade / 0.185, 1.0); // 深色墨线仍随原画过渡。
	vec3 pigment = mix(petal_shadow.rgb * low * low, petal_mid.rgb, clamp((shade - 0.185) / 0.245, 0.0, 1.0));
	pigment = mix(pigment, petal_light.rgb, clamp((shade - 0.43) / 0.48, 0.0, 1.0));
	COLOR = phase_surface(torchwood_surface_heat(vec4(mix(art.rgb, pigment, petal), art.a) * petal_modulate, FRAGCOORD.xy, TIME), UV);
}
