// A11 的横向火流与被气流卷走的烟尘共用一张局部面片。
shader_type canvas_item;
render_mode unshaded, blend_mix;

// 三个尺度取样这张 128×128 无缝噪声。
uniform sampler2D noise_field : repeat_enable, filter_linear;
// X 为战斗秒，Y 为装药初相，ZW 为本地风剪强度。
instance uniform vec4 flow = vec4(0.0);
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	float age = flow.x; // 火烟随战斗暂停和倍速。
	vec2 p = UV * 2.0 - 1.0; // 面片随横向爆射和扩散尺寸共同扩大。
	float split = clamp(p.x * 2.8, -1.0, 1.0); // 两翼各自向外卷动。
	float tearing = smoothstep(0.23, 1.19, age); // 热团冷却后逐步撕成不连通的烟片。
	vec2 drift = vec2(split * (0.19 + tearing * 0.30), -0.092) * age + flow.zw * age * 0.13; // 环境风输运叠加爆炸内流。
	vec2 sample_point = p * vec2(0.53, 0.59) + vec2(flow.y * 1.31, flow.y * 0.79) - drift;
	float roll = texture(noise_field, sample_point).r; // 大块气团的涡芯。
	float fold = texture(noise_field, sample_point * vec2(1.70, 1.53) + vec2(roll * 0.24, age * 0.16) + vec2(0.31, 0.42)).r; // 卷入的细褶。
	float grit = texture(noise_field, sample_point * vec2(3.60, 2.48) + vec2(age * 0.13, fold * 0.21)).r; // 烟边的细碎卷流。

	float axis = 0.16 * sin(p.x * 7.8 + flow.y * 9.2 + age * 3.8) + (roll - 0.52) * 0.28; // 不规则上下分离的两翼脊线。
	axis += flow.w * p.x * tearing * 0.29;
	vec2 q = vec2(p.x, p.y - axis);
	float left = 1.0 - smoothstep(0.09, 1.0, length((q + vec2(0.36, 0.16)) * vec2(1.73, 1.19))); // 左翼上层烟核先卷离。
	float right = 1.0 - smoothstep(0.08, 1.0, length((q - vec2(0.36, 0.14)) * vec2(1.68, 1.27))); // 另一翼的厚度与高度不同。
	float bridge = (1.0 - smoothstep(0.13, 1.0, length(q * vec2(1.20, 1.54)))) * (0.80 - 0.25 * tearing); // 爆心处的连续体随冷却变稀。
	float volume = max(bridge, max(left, right));
	float wrinkles = (roll - 0.5) * 0.52 + (fold - 0.5) * 0.60 + (grit - 0.5) * 0.28; // 轮廓保留粗细不同的缺口。
	float density = smoothstep(0.085 + 0.19 * tearing, 0.72 + 0.08 * tearing, volume + wrinkles * (0.82 + 0.39 * tearing));
	float border = (1.0 - smoothstep(0.78, 1.0, abs(p.x))) * (1.0 - smoothstep(0.65, 1.0, abs(p.y))); // 所有卷层都可连续衰减到面片外。

	float ignite = smoothstep(0.005, 0.057, age); // 硬闪过后火球才进入深橙的宽涌流。
	float cooling = 1.0 - smoothstep(0.133, 0.53, age);
	float fire_cells = smoothstep(0.14, 0.79, volume + wrinkles * 1.12 + (fold - 0.45) * 0.46); // 火纹有透明裂口和较亮的卷曲内部。
	float fire_a = fire_cells * cooling * ignite * 0.97;
	float ash_tail = smoothstep(0.037, 0.21, age) * (1.0 - smoothstep(0.54, 1.57, age)); // 暗烟压过残火之后逐步透明。
	float cut = smoothstep(0.24 + 0.19 * tearing, 0.78 + 0.09 * tearing, roll * 0.32 + fold * 0.50 + grit * 0.18); // 烟团晚段由流动的断口剥离。
	float ash_a = ash_tail * density * (0.82 + 0.12 * fold) * mix(1.0, 0.44 + 0.56 * cut, tearing);
	float ridge = smoothstep(0.19, 0.82, roll * 0.29 + fold * 0.33 + grit * 0.38); // 灰亮卷脊和厚炭腹的局部对比。
	vec3 ash = mix(vec3(0.038, 0.039, 0.053), vec3(0.43, 0.37, 0.33), ridge);
	float hot = smoothstep(0.29, 0.85, fire_cells * 0.47 + fold * 0.49 + grit * 0.18);
	vec3 fuel = mix(vec3(0.52, 0.055, 0.018), vec3(1.0, 0.36, 0.022), hot); // 赤红的薄边包着浓橙火流。
	float crown = smoothstep(0.37, 0.81, hot) * cooling; // 白金色只出现在狭小热纹内，未覆盖整团。
	fuel = mix(fuel, vec3(1.0, 0.90, 0.48), crown * 0.87);

	float flash = (0.84 + 0.16 * smoothstep(0.0, 0.013, age)) * (1.0 - smoothstep(0.019, 0.077, age)); // 一次独立的冷白压力闪。
	float halo = flash * (1.0 - smoothstep(0.05, 0.98, length(vec2(p.x * 0.96, p.y * 1.87)))); // 蓝白外焰旁保留薄金色光晕。
	float center = flash * (1.0 - smoothstep(0.015, 0.32, abs(p.y))) * (1.0 - smoothstep(0.16, 0.98, abs(p.x)));
	float light_a = min(0.96, halo * 0.49 + center * 0.73);
	vec3 flash_ink = mix(vec3(1.0, 0.55, 0.16), vec3(0.32, 0.76, 1.0), smoothstep(0.14, 0.65, center));
	flash_ink = mix(flash_ink, vec3(1.0, 0.985, 0.93), smoothstep(0.52, 0.91, center));
	float under_a = ash_a * (1.0 - fire_a); // 暗烟从火纹空隙之下透出。
	float body_a = fire_a + under_a;
	float opacity = light_a + body_a * (1.0 - light_a);
	vec3 pigment = (flash_ink * light_a + (fuel * fire_a + ash * under_a) * (1.0 - light_a)) / max(opacity, 0.001);
	COLOR = vec4(pigment, opacity * border) * tint;
}
