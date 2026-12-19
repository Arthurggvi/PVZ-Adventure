// 从毁灭菇爆心扩散到整个战场的一次曝光，底层矩形始终透明。
shader_type canvas_item;
render_mode unshaded, blend_mix;

#include "res://shaders/adventure/doom_promotion_palette.gdshaderinc"

// 首闪中心相对于有效画幅的 UV。
uniform vec2 focus_uv = vec2(0.5);
// 首闪取主爆染料，白热中心保有原来的亮度。
uniform vec4 promotion_dye : source_color = vec4(0.0);
// 起爆时由演出设为 1，随后平滑降至 0。未启动时不产生曝光。
uniform float pulse = 0.0;

void fragment() {
	float spread = mix(1.24, 0.84, pulse); // 短闪较集中，残光扩得更宽。
	vec2 ray = (UV - focus_uv) / (vec2(0.37, 0.51) * spread); // 横向舒展的散射斑。
	float spill = exp(-dot(ray, ray)); // 中心向边缘连续衰减。
	float glow = spill * smoothstep(0.13, 0.91, pulse); // 暖白只在刚起爆时贴着爆心。
	vec3 light = mix(vec3(0.83, 0.72, 0.97), vec3(1.0, 0.95, 0.88), glow); // 白紫曝光退成淡薰衣草色。
	if (promotion_dye.a > 0.0) {
		light = doom_blast_palette(light, promotion_dye.rgb);
	}
	COLOR = vec4(light, pulse * (0.12 + 0.22 * spill));
}
