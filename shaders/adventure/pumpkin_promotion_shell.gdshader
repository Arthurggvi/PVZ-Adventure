shader_type canvas_item;
#include "res://shaders/adventure/wonderland/phase_mist.gdshaderinc"

// 同一色阶覆盖原图的壳内暗部、果皮与亮边。
uniform vec4 shell_shadow : source_color;
uniform vec4 shell_mid : source_color;
uniform vec4 shell_light : source_color;
// 保留原动画透明度、受击色和环境色。
varying vec4 shell_modulate;

void vertex() {
	phase_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	shell_modulate = COLOR;
}

void fragment() {
	vec4 source = texture(TEXTURE, UV); // 着色沿用当前健康或受损帧的原生轮廓。
	float shade = dot(source.rg, vec2(0.22, 0.78)); // 记录沟槽、内壁与壳缘反光的原生深浅。
	float pigment = smoothstep(0.065, 0.22, source.r - source.b) * smoothstep(0.045, 0.16, shade); // 限定果皮的暖色，保留近黑的裂纹与轮廓。
	vec3 peel = mix(shell_shadow.rgb, shell_mid.rgb, clamp((shade - 0.165) / 0.415, 0.0, 1.0));
	peel = mix(peel, shell_light.rgb, clamp((shade - 0.58) / 0.35, 0.0, 1.0));
	COLOR = phase_surface(vec4(mix(source.rgb, peel, pigment), source.a) * shell_modulate, UV);
}
