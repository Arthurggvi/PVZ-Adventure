shader_type canvas_item;
#include "res://shaders/adventure/wonderland/phase_mist.gdshaderinc"

// 漆面暗部、主色和反光沿用原画的光向。
uniform vec4 enamel_shadow : source_color;
uniform vec4 enamel_mid : source_color;
uniform vec4 enamel_light : source_color;
// 透传原动画的淡入、受击和环境色。
varying vec4 magnet_modulate;

vec3 enamel(float shade) {
	vec3 color = mix(enamel_shadow.rgb, enamel_mid.rgb, clamp((shade - 0.12) / 0.135, 0.0, 1.0));
	return mix(color, enamel_light.rgb, clamp((shade - 0.255) / 0.30, 0.0, 1.0));
}

void vertex() {
	phase_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	magnet_modulate = COLOR;
}

void fragment() {
	vec4 art = texture(TEXTURE, UV); // 原生磁铁贴图提供轮廓和明暗。
	vec3 core = texture(TEXTURE, vec2(0.50, 0.72)).rgb; // 四张磁铁原图都在 U 形底部保留实色漆面。
	float shade = dot(art.rgb, vec3(0.45, 0.38, 0.17));
	float paint = 0.0; // 漆面蒙版与中性的金属端头分开。
	vec3 color = art.rgb;
	if (min(core.g, core.b) - core.r > 0.25) {
		float charge = clamp((shade - 0.48) / 0.44, 0.0, 1.0); // 吸取时亮芯抬升，暗部仍由原画区分。
		paint = smoothstep(0.22, 0.44, min(art.g, art.b) - art.r) * smoothstep(0.45, 0.91, art.a);
		color = mix(enamel(0.255 + 0.26 * charge), vec3(0.93, 0.98, 1.0), 0.30 + 0.38 * charge);
	} else if (core.r - max(core.g, core.b) < 0.16) {
		paint = smoothstep(0.013, 0.048, art.r - max(art.g, art.b)); // 休眠、消化帧只保留少量旧漆色。
		color = mix(art.rgb, enamel(shade), 0.73) * 0.82;
	} else {
		paint = smoothstep(0.075, 0.24, art.r - max(art.g, art.b)); // 待机漆面是饱和的暖色区。
		color = enamel(shade);
	}
	COLOR = phase_surface(vec4(mix(art.rgb, color, paint), art.a) * magnet_modulate, UV);
}
