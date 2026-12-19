shader_type canvas_item;
render_mode unshaded;

// 原刀锋的帧格、投影与时间来自共享的实际斩击。
uniform vec2 frame_tile = vec2(0.0);
uniform vec2 blade_mapping = vec2(1.0, 0.0);
uniform float windup = 0.0;
uniform float after_hit = -0.35;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(blade_mapping.x, 1.0); // 原投影的外接宽度转回刀刃带。
	float cross_blade = p.x + p.y * blade_mapping.y; // 还原刀刃 30 度倾斜。
	float age = max(0.0, after_hit); // 起手不推进接触后的运动。
	float landed = step(0.0, after_hit); // 实际命中事件。
	float fade = smoothstep(0.28, 1.03, age); // 脱离本体的暗翅先融入背景。
	vec2 blade_space = vec2(0.79 + cross_blade * 0.82 + fade * 0.015, 0.012 + p.y * 1.26); // 原峰值轮廓的坐标。
	vec2 art = blade_space.x * vec2(0.6480, 0.7616) + blade_space.y * vec2(-0.7616, 0.6480); // 保持原图集的斜画法。
	vec2 atlas_uv = (frame_tile * 260.0 + 2.5 + clamp(art, 0.0, 1.0) * 255.0) / vec2(1560.0, 1040.0); // 透明护边内采样。
	vec4 blade = texture(TEXTURE, atlas_uv);
	vec2 trim = min(art, 1.0 - art); // 画布截边做轻羽化。
	float tips = 1.0 - smoothstep(0.39, 0.499, abs(p.y)); // 两端从实刃过渡到雾，而不是整屏提亮。
	float metal = dot(blade.rgb, vec3(0.26, 0.60, 0.14)); // 将原紫色像素化成钢面的可辨明暗。
	float edge_value = smoothstep(0.37, 0.94, metal); // 白刃仅由原图最亮部分提供。
	float moving_head = smoothstep(-0.02, 0.23, age); // 下端接触后，极窄银光沿刀线爬向远端。
	float run = (1.0 - smoothstep(0.018, 0.20, abs(p.y - mix(0.40, -0.44, moving_head)))) * landed * (1.0 - smoothstep(0.18, 0.27, age));
	float pulse = (1.0 - smoothstep(0.006, 0.068, abs(cross_blade))) * run; // 局部刀口瞬态。
	vec3 shadow = vec3(0.065, 0.033, 0.098); // 紫黑的钢与灰雾叠底。
	vec3 body = mix(shadow, vec3(0.52, 0.40, 0.72), smoothstep(0.10, 0.72, metal));
	vec3 color = mix(body, vec3(0.97, 0.92, 1.0), max(edge_value * 0.91, pulse)); // 银亮面只出现在刀口或原亮焰。
	float coverage = blade.a * smoothstep(0.0, 0.014, min(trim.x, trim.y)) * tips;
	float intensity = mix(windup * 0.53, 1.0 - fade, landed); // 刀身更快退出，让余震转入脚下。
	COLOR = vec4(color, coverage * intensity);
}
