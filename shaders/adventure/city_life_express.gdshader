shader_type canvas_item;
render_mode unshaded;

// 与冥镰共用的原始动作格、外接框剪切、蓄势值和触地秒。
uniform vec2 frame_tile;
uniform vec2 blade_mapping = vec2(1.0, 0.0);
uniform float windup = 0.0;
uniform float after_hit = -0.35;

void fragment() {
	vec2 p = (UV - 0.5) * vec2(blade_mapping.x, 1.0); // 还原命中带。
	float x = p.x + p.y * blade_mapping.y; // 纵斩保留原始倾角。
	vec2 sheet = vec2(0.79 + x * 0.82, 0.012 + p.y * 1.26); // 峰值时沿用原刃心。
	vec2 art = sheet.x * vec2(0.6480, 0.7616) + sheet.y * vec2(-0.7616, 0.6480); // 图集坐标。
	vec2 uv = (frame_tile * 260.0 + 2.5 + clamp(art, 0.0, 1.0) * 255.0) / vec2(1560.0, 1040.0); // 两像素护边。
	vec4 ink = texture(TEXTURE, uv); // 原始变形和轮廓。
	vec2 trim = min(art, 1.0 - art); // 图格内沿。
	float inside = smoothstep(0.0, 0.014, min(trim.x, trim.y)) * (1.0 - smoothstep(0.39, 0.499, abs(p.y))); // 尖端羽化。
	float age = max(0.0, after_hit); // 接触后的秒数。
	float burst = 1.0 - smoothstep(0.03, 0.33, age); // 及时露出草坪。
	float light = dot(ink.rgb, vec3(0.26, 0.60, 0.14)); // 继承体积明暗。
	float arrows = abs(fract(8.0 * (p.y + 0.55 * abs(x) - after_hit * 1.1)) - 0.5); // 亮焰中移动的反光箭头。
	float stripe = (1.0 - smoothstep(0.095, 0.132, arrows)) * smoothstep(0.035, 0.090, abs(x)); // 刀口留白。
	vec3 jam = mix(vec3(0.28, 0.075, 0.29), vec3(1.0, 0.25, 0.29), smoothstep(0.04, 0.46, light)); // 浆果色的烟尾。
	vec3 body = mix(jam, vec3(1.0, 0.72, 0.085), smoothstep(0.33, 0.67, light + 0.21 * stripe)); // 蜂蜜色亮带。
	float rim = smoothstep(0.61, 0.94, light) + (1.0 - smoothstep(0.006, 0.059, abs(x))) * burst; // 最亮一瞬的乳白刃线。
	float power = mix(windup * 0.53, (0.64 + 0.36 * burst) * (1.0 - smoothstep(0.19, 0.93, age)), step(0.0, after_hit)); // 沿时间消隐。
	COLOR = vec4(mix(body, vec3(1.0, 1.0, 0.86), min(rim, 1.0)), ink.a * power * inside);
}
