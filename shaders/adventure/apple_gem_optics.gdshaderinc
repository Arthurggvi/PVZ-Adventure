// 尾迹与破裂后的断面共用战场反射、透射和逐灯光照。只读引擎的画布快照，齐射不逐弹复制视口。
#include "res://shaders/adventure/apple_gem_lighting.gdshaderinc"

uniform sampler2D surroundings : hint_screen_texture, repeat_disable, filter_linear_mipmap; // 当前战场已绘制的地表、阴影和邻近受光物体。
uniform int mineral; // 与果体一致的矿物索引。
uniform vec4 shadow_tint : source_color; // 厚处吸收后的透色。
uniform vec4 body_tint : source_color; // 矿物本色。
uniform vec4 fire_tint : source_color; // 薄边折射色。
varying float magnification; // 世界像素到屏幕像素的倍率，让近景仍取同一片环境。

// [param n] 是翻转后的切面法线，[param depth] 为归一化光程，[param phase] 是晶体内部的色散相位。
// 返回材料的反射率，亮度只由该处的环境与实际灯光提供。
vec3 stone_color(vec3 n, float depth, float phase) {
	vec3 albedo = mix(body_tint.rgb, shadow_tint.rgb, depth * depth * 0.96); // 光程越长，矿物对透射光的吸收越强。
	albedo = mix(albedo, fire_tint.rgb, 0.62 * (1.0 - smoothstep(0.0, 0.48, depth)));
	if (mineral >= 6) {
		float angle = phase + dot(n, vec3(0.34, 0.23, 0.56)); // 欧泊游彩和钻石火彩取决于入射面倾角。
		vec3 dispersion = 0.57 + 0.43 * cos(TAU * (angle + vec3(0.0, 0.6667, 0.3333))); // 三色在不同光程下的相对透射率。
		albedo = mix(albedo, dispersion, mineral == 7 ? 0.78 : 0.49 * (1.0 - n.z));
	}
	return albedo;
}

// [param uv] 为片元所在的屏幕位置，[param pixel] 为屏幕像素尺寸。[param n] 控制反射方向，
// [param tint] 和 [param depth] 分别控制透色与折射距离。[param clarity] 表示材料的透明度，金属只反光。
vec3 scene_glass(vec2 uv, vec2 pixel, vec3 n, vec3 tint, float depth, float clarity) {
	vec2 unit = pixel * magnification; // 镜头变焦后沿相同世界距离采光。
	float lod = log2(max(magnification, 0.25)); // 局部光场随镜头分辨率选择相应层级。
	vec2 ray = 2.0 * n.z * n.xy; // 视线关于切面法线的反射方向在画布上的投影。
	vec3 field = textureLod(surroundings, uv, 4.8 + lod).rgb; // 周围一小片战场的平均光色。
	vec3 reflected = textureLod(surroundings, uv + unit * ray * 39.0, 2.25 + lod).rgb; // 随晶体转动掠过的实景反射。
	vec2 bend = uv - unit * n.xy * (4.0 + 13.0 * depth); // 厚处折射偏移更远。
	vec2 fringe = unit * n.xy * (mineral >= 6 ? 2.0 : 0.68); // 三色的折射率差异在钻石和欧泊上更明显。
	vec3 transmitted = textureLod(surroundings, bend, max(0.0, lod)).rgb; // 保留透过晶体看到的景物细节。
	transmitted.r = textureLod(surroundings, bend - fringe, max(0.0, lod)).r;
	transmitted.b = textureLod(surroundings, bend + fringe, max(0.0, lod)).b;
	vec3 light_field = mix(field, reflected, 0.63); // 朝向不同的切面接收不同环境光。
	float luma = dot(light_field, vec3(0.2126, 0.7152, 0.0722)); // 保留矿物本色的散射分量。
	vec3 irradiance = mix(light_field, vec3(luma), 0.35); // 周边色温仍随战场变化。
	vec3 volume = tint * irradiance * (1.4 * inversesqrt(0.2 + luma)); // 保留夜色中的矿物色差，零入射依然全黑。
	float transmission = mineral == 0 ? 0.0 : clarity * (1.0 - depth * 0.82) * (mineral == 3 ? 0.53 : 1.0); // 黑曜石吸光较强。
	vec3 filtered = transmitted * mix(vec3(1.0), tint, 0.32 + 0.44 * depth); // 附近纹理穿过有色玻璃后产生偏色。
	volume = mix(volume, filtered, transmission);
	float fresnel = 0.08 + 0.92 * pow(1.0 - clamp(n.z, 0.0, 1.0), 4.0); // 趋近掠射角时更多地映出周围景物。
	vec3 reflection = reflected * (mineral == 0 ? fire_tint.rgb : vec3(1.0)); // 金属反射带本色。
	return mix(volume, reflection, fresnel) + reflection * (0.08 + 0.42 * (1.0 - depth));
}
