shader_type canvas_item;
render_mode unshaded;

#include "res://shaders/ui/boss_chrome.gdshaderinc"

uniform vec4 accent : source_color = vec4(0.81, 0.67, 0.45, 1.0);
// 剩余比例、迟滞比例、阶段叠化和受击高光均由宿主在变化时推送。
uniform vec4 vitals = vec4(1.0, 1.0, 0.0, 0.0);
// 亮边在登场与转阶段扫过刻纹。零表示效果结束，无着色器时钟。
uniform float sheen_progress : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * vec2(348.0, 68.0);
	float aa = max(fwidth(p.x), fwidth(p.y)) * 0.45;
	float shell = boss_chamfer(p, vec2(1.0, 2.0), vec2(346.0, 64.0), 13.0);
	float inset = boss_chamfer(p, vec2(4.0, 5.0), vec2(340.0, 58.0), 10.0);
	vec3 ink = boss_phase_ink(accent.rgb, vitals.z);
	float bevel = clamp(1.06 - UV.y * 0.83 - UV.x * 0.20, 0.0, 1.0);
	vec3 frame = mix(vec3(0.09, 0.054, 0.046), boss_brass(bevel), boss_coverage(shell - 1.1, aa));
	vec3 plate = mix(vec3(0.112, 0.090, 0.084), vec3(0.215, 0.158, 0.134), 1.0 - UV.y);
	plate += ink * (0.042 * (1.0 - UV.x) + 0.025 * vitals.z);
	vec3 result = mix(frame, plate, boss_coverage(inset, aa));
	float rail = boss_coverage(0.70 - abs(p.y - 5.5), aa) * boss_coverage(p.x - 63.0, aa) * boss_coverage(331.0 - p.x, aa);
	vec3 polished = mix(boss_brass(0.87), ink, vitals.z * 0.43);
	result = mix(result, polished, rail * (0.44 + 0.19 * vitals.z));
	float pins = max(2.4 - length(p - vec2(334.0, 9.6)), 2.4 - length(p - vec2(334.0, 58.4)));
	result = mix(result, boss_brass(0.77), boss_coverage(pins, aa) * 0.71);

	// 铭牌底线和两枚阶段刻印在缩窄时仍可分辨。
	float title_rule = boss_coverage(boss_chamfer(p, vec2(72.0, 32.0), vec2(262.0, 1.2), 1.0), aa);
	result = mix(result, boss_brass(0.46), title_rule * 0.54);
	float step_ink = boss_coverage(0.55 - abs(p.y - 19.5), aa) * boss_coverage(p.x - 303.0, aa) * boss_coverage(332.0 - p.x, aa);
	result = mix(result, boss_brass(0.47), step_ink * 0.54);
	float left_rune = 5.9 - abs(p.x - 310.0) - abs(p.y - 19.5);
	float right_rune = 6.6 - abs(p.x - 326.0) - abs(p.y - 19.5);
	float rune_frame = max(boss_coverage(left_rune, aa), boss_coverage(right_rune, aa));
	result = mix(result, boss_brass(0.64), rune_frame);
	result = mix(result, mix(accent.rgb, vec3(0.40, 0.27, 0.22), vitals.z * 0.68), boss_coverage(left_rune - 1.8, aa));
	result = mix(result, mix(vec3(0.14, 0.10, 0.09), ink, vitals.z), boss_coverage(right_rune - 1.8, aa));

	// 血槽始终只有一套几何，主血量与余量共用同一道刻线和切角。
	vec2 meter_pos = vec2(71.0, 39.0);
	vec2 meter_size = vec2(264.0, 16.0);
	float meter = boss_chamfer(p, meter_pos, meter_size, 5.5);
	float groove = boss_chamfer(p, meter_pos + vec2(1.8), meter_size - vec2(3.6), 4.0);
	result = mix(result, boss_brass(0.38), boss_coverage(meter, aa));
	vec2 channel = (p - meter_pos - vec2(1.8)) / (meter_size - vec2(3.6));
	float health = boss_coverage((vitals.x - channel.x) * 260.4, aa) * step(0.0001, vitals.x);
	float after = boss_coverage((vitals.y - channel.x) * 260.4, aa) * step(0.0001, vitals.y);
	vec3 empty = vec3(0.067, 0.052, 0.049) + ink * (0.063 + 0.05 * vitals.z);
	vec3 tail = mix(vec3(0.50, 0.24, 0.13), vec3(0.85, 0.49, 0.26), 1.0 - clamp(channel.y, 0.0, 1.0));
	vec3 deep = ink * 0.45 + vec3(0.09, 0.043, 0.037);
	vec3 bright = mix(ink, vec3(1.0, 0.91, 0.75), 0.40);
	vec3 vitality = mix(deep, bright, 1.0 - smoothstep(0.04, 1.0, channel.y));
	float cut = 1.0 - smoothstep(0.0, 0.024, abs(channel.x - vitals.x));
	vitality += vec3(0.43, 0.28, 0.16) * cut * vitals.w;
	vec3 channel_color = mix(mix(empty, tail, after), vitality, health);
	float ticks = 1.0 - smoothstep(0.0, 0.026, abs(fract(channel.x * 4.0 + 0.5) - 0.5));
	channel_color = mix(channel_color, vec3(0.145, 0.091, 0.071), ticks * 0.22 * step(0.47, channel.y));
	result = mix(result, channel_color, boss_coverage(groove, aa));

	if (sheen_progress > 0.0) {
		float sweep_x = mix(53.0, 378.0, 1.0 - sheen_progress);
		float across = abs(p.x - sweep_x + (p.y - 34.0) * 0.58);
		float rim_light = max(1.0 - smoothstep(0.7, 5.7, shell), 1.0 - smoothstep(0.5, 3.5, abs(meter)));
		float body_light = (1.0 - smoothstep(2.0, 34.0, across)) * (0.11 + 0.15 * vitals.z);
		float cut_light = (1.0 - smoothstep(0.5, 18.0, across)) * rim_light * 0.48;
		vec3 shine = mix(vec3(1.0, 0.85, 0.63), ink, 0.18 + 0.29 * vitals.z);
		result += shine * (body_light + cut_light) * sheen_progress;
	}
	COLOR = vec4(result, boss_coverage(shell, aa)) * COLOR;
}
