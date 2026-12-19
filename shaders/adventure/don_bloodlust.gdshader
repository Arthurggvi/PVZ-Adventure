shader_type canvas_item;
render_mode unshaded, blend_mix;

// 真实的五秒战斗时钟，场景暂停时所有层停在同一相位。
uniform float age = 0.0;
// 只有实际本体受伤的回执推开新一轮波峰。
uniform float contact = -10.0;
// 受击质心在实际棋盘矩形内的归一化坐标。
uniform vec2 source_uv = vec2(0.5);
// 棋面宽高比，保证地表波有自然的透视。
uniform float aspect = 1.9;
// 本次实际损失只轻微调节高光强度。
uniform float strength = 0.0;

float lattice(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float soft_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 part = fract(p);
	vec2 blend = part * part * (3.0 - 2.0 * part);
	return mix(
		mix(lattice(cell), lattice(cell + vec2(1.0, 0.0)), blend.x),
		mix(lattice(cell + vec2(0.0, 1.0)), lattice(cell + vec2(1.0, 1.0)), blend.x), blend.y);
}

void fragment() {
	vec2 p = UV;
	float enter = smoothstep(0.0, 0.50, age);
	float drain = 1.0 - smoothstep(5.04, 5.45, age);
	// 每块战场之外自然退去，边缘留出薄潮痕。
	vec2 side = min(p, vec2(1.0) - p);
	float edge = smoothstep(0.0, 0.047, side.x) * smoothstep(0.0, 0.064, side.y);
	float shoreline = smoothstep(0.028, 0.043, min(side.x, side.y))
		* (1.0 - smoothstep(0.043, 0.058, min(side.x, side.y)));

	// 两个速度和行进方向不同的流层，细流贴着主红色浪脊卷过。
	vec2 surface = p * vec2(aspect, 1.0);
	float large = soft_noise(surface * vec2(6.1, 4.4) + vec2(-0.68, 0.17) * age);
	float broken = soft_noise(surface * vec2(18.0, 11.5) + vec2(0.63, -0.72) * age);
	float phase = p.x * 37.0 - p.y * 14.0 - age * 5.7
		+ sin(p.y * 13.0 + age * 1.9) * 2.15 + large * 3.2;
	float pulse = 0.5 + 0.5 * sin(phase);
	float eddies = 0.5 + 0.5 * sin(p.x * 56.0 + p.y * 17.0 + age * 3.9 + broken * 4.3 - pulse * 1.4);
	float shoulders = pow(pulse, 2.3) * (0.55 + broken * 0.55);
	float whitewater = pow(pulse, 17.0) * (0.31 + broken * 0.67)
		+ pow(eddies, 11.0) * (0.11 + shoulders * 0.36);
	float seams = pow(max(0.0, 1.0 - abs(eddies - pulse) * 3.5), 12.0)
		* smoothstep(0.18, 0.80, large);

	// 回执后由实际承伤区域开始，沿着底面压成非同心、红金分离的波前。
	float since = max(0.0, age - contact);
	float reach_fade = 1.0 - smoothstep(0.30, 0.97, since);
	vec2 across = (p - source_uv) * vec2(0.68 * aspect, 1.24);
	float radius = length(across);
	float crest = radius - since * 1.86 - large * 0.034;
	float body_crest = crest * 11.3;
	float front_crest = (crest - 0.060) * 35.0;
	float back_crest = (crest + 0.12) * 17.0;
	float contact_wave = exp(-body_crest * body_crest) * reach_fade * strength;
	float hot_edge = exp(-front_crest * front_crest) * reach_fade * strength;
	float chasing = exp(-back_crest * back_crest) * reach_fade * strength
		* (0.35 + broken * 0.65);
	float origin = exp(-since * 14.0) * exp(-radius * 8.0) * strength;

	// 黑漆槽底、红色浪面、亮边及实际受击后的金白脊。
	vec3 pitch = vec3(0.130, 0.015, 0.067);
	vec3 crimson = vec3(0.76, 0.025, 0.16);
	vec3 lacquer = vec3(0.99, 0.145, 0.23);
	vec3 hot = vec3(1.0, 0.66, 0.42);
	vec3 shine = vec3(1.0, 0.84, 0.61);
	vec3 water = mix(pitch, crimson, clamp(0.16 + large * 0.39 + shoulders * 0.46, 0.0, 1.0));
	water = mix(water, lacquer, clamp(whitewater * 0.52 + contact_wave * 0.53 + chasing * 0.45, 0.0, 1.0));
	water = mix(water, hot, clamp(whitewater * shoulders * 0.29 + seams * 0.18 + shoreline * shoulders * 0.19, 0.0, 1.0));
	water = mix(water, shine, clamp(hot_edge * (0.86 + 0.14 * broken) + origin * 0.85, 0.0, 1.0));
	float body = 0.26 + 0.25 * large + 0.14 * shoulders + 0.13 * whitewater
		+ 0.19 * contact_wave + 0.16 * hot_edge + 0.09 * origin;
	COLOR = vec4(water, edge * enter * drain * min(body, 0.79));
}
