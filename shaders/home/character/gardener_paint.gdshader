// 家园的日光、天空和家具灯共同照亮园丁，纹理保留原画的明暗笔触。
shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://shaders/home/cutaway_dither.gdshaderinc"

// 家园交接镜头时与脚下地板使用相同的覆盖率。
uniform float coverage : hint_range(0.0, 1.0) = 1.0;
// 服装使用整张绘制色，脸部使用包含表情和泪痕的四格图集。
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// 面部能略多接收侧光，使帽檐下的眉眼和泪线保持可辨。
uniform bool is_face = false;
// 分量依次对应啜泣、泪痕长度及右脸擦泪的进度。
uniform vec3 expression_weights = vec3(0.0);

void fragment() {
	vec4 color = texture(paint, UV); // 中性表情或当前身上的绘制色。
	if (is_face) {
		float tear = clamp(expression_weights.y, 0.0, 1.0);
		// 普通表情只需要中性原画；泪痕长度为零时不读取含泪图。
		if (expression_weights.x != 0.0 || tear > 0.0) {
			vec3 sad = texture(paint, UV + vec2(0.5, 0.0)).rgb;
			color.rgb = mix(color.rgb, sad, expression_weights.x);
			if (tear > 0.0) {
				vec3 wet = texture(paint, UV + vec2(0.0, 0.5)).rgb;
				float length_mask = smoothstep(0.94, 1.08, UV2.y + 1.16 * tear);
				float wiped = (1.0 - step(0.5, UV2.x)) * expression_weights.z;
				color.rgb += (wet - sad) * length_mask * tear * (1.0 - wiped);
			}
		}
	}
	// 完全不透明的覆盖率无需计算屏幕抖动；原画的透明发片仍按原阈值裁剪。
	if (color.a < 0.4 || (coverage < 1.0 && home_dither(FRAGCOORD.xy) >= coverage)) {
		discard;
	}
	// 给正午受直射的皮肤和浅色亚麻留出亮部余量，夜间仍由房间本身的天光填色。
	ALBEDO = color.rgb * (is_face ? 0.79 : 0.82);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float wrap = is_face ? 0.38 : 0.14; // 皮肤在侧光里有较宽的半明部，草帽和衣褶的分面略清楚。
	float facing = clamp((dot(NORMAL, LIGHT) + wrap) / (1.0 + wrap), 0.0, 1.0); // 当前灯在这处表面的入射角。
	float tone = mix(facing, smoothstep(0.12, 0.78, facing), 0.32); // 软化明暗交界，转身时连续越过色阶。
	float received = ATTENUATION; // 日光保留原有投影和帽檐遮蔽，点光沿用灯具实际衰减。
	if (LIGHT_IS_DIRECTIONAL) {
		float strength = max(LIGHT_COLOR.r, max(LIGHT_COLOR.g, LIGHT_COLOR.b)) / PI; // 按灯自身能量收住晴昼高光，微弱的月光保留原有色相。
		received /= 1.0 + 0.86 * strength;
	} else {
		received /= 1.0 + 0.28 * received; // 贴近灯泡时渐缓增亮，保留脸上和衣料的绘制层次。
	}
	DIFFUSE_LIGHT += tone * received * LIGHT_COLOR / PI;
}
