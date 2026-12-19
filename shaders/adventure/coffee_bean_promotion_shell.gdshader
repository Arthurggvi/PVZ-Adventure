shader_type canvas_item;
#include "res://shaders/adventure/wonderland/phase_mist.gdshaderinc"

// 豆壳的阴面、主色和迎光边沿用原画的明暗位置。
uniform vec4 bean_shadow : source_color;
uniform vec4 bean_mid : source_color;
uniform vec4 bean_light : source_color;
// 淡出、自身颜色及环境乘色在重映射后正常合成。
varying vec4 bean_modulate;

void vertex() {
	phase_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	bean_modulate = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV); // 待机豆壳和碎屑均使用当前原生贴图。
	float shade = dot(art.rgb, vec3(0.45, 0.45, 0.10)); // 保留豆壳左右明暗和表面细纹。
	float bean = smoothstep(0.010, 0.076, art.g - art.b)
		* smoothstep(0.050, 0.17, art.r - art.b)
		* smoothstep(0.040, 0.13, shade); // 粉色眼睛、嘴和近黑轮廓保留所在颜色。
	float low = min(shade / 0.22, 1.0); // 碎裂末段的低亮度沿用原生收暗。
	vec3 pigment = mix(bean_shadow.rgb * low * low, bean_mid.rgb, clamp((shade - 0.22) / 0.195, 0.0, 1.0));
	pigment = mix(pigment, bean_light.rgb, clamp((shade - 0.415) / 0.34, 0.0, 1.0));
	COLOR = phase_surface(vec4(mix(art.rgb, pigment, bean), art.a) * bean_modulate, UV);
}
