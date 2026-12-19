shader_type canvas_item;
render_mode unshaded;

uniform sampler2D phase_noise : repeat_enable, filter_linear; // 与体表共用的灰度噪声。
uniform float phase_clock = 0.0; // 随学校相位推进的游戏秒数。
varying flat vec2 plume; // 分别保存雾卷的归一化种子与左右翻向。

void vertex() {
	plume = INSTANCE_CUSTOM.rg;
}

void fragment() {
	vec2 local = UV * 2.0 - 1.0; // 挂点附近的局部空间。
	local.x *= mix(-1.0, 1.0, plume.y);
	float age = fract(phase_clock * mix(0.49, 0.60, plume.x) + plume.x); // 错开每团雾约两秒的升腾周期。
	float dissolve = smoothstep(0.02, 0.19, age) * (1.0 - smoothstep(0.66, 1.0, age)); // 雾卷稍作停留，散开后完全收尽。
	vec2 center = mix(vec2(-0.20, 0.21), vec2(0.20, -0.24), age); // 从肩臂侧缘轻升，逐渐向外舒展。
	vec2 p = (local - center) * vec2(1.0, 1.15); // 雾卷略扁，体积集中在肩臂高度。
	float grain = texture(phase_noise, p * 0.57 + vec2(plume.x * 3.72, plume.x * 5.08)).r; // 随雾团移动的疏密变化。
	float sweep = mix(2.95, 3.60, age); // 雾卷散开时延长弯曲的尾部，单位弧度。
	float angle = mod(1.70 + age * 0.47 - atan(p.y, p.x + 0.0001) + TAU, TAU); // 由肢体侧面向上翻转。
	float along = clamp(angle / sweep, 0.0, 1.0); // 卷弧中从起始侧到尾部的位置。
	float spine = mix(0.30, 0.49, age) + along * 0.13 + (grain - 0.5) * 0.18; // 随抬升展开并起伏的卷心半径。
	float width = mix(0.32, 0.19, along) + (grain - 0.5) * 0.10; // 卷腹略厚，尾部逐渐变细。
	float band = 1.0 - smoothstep(0.015, width, abs(length(p) - spine)); // 从较亮的卷腹向两侧散开。
	float taper = smoothstep(0.05, 0.58, angle) * (1.0 - smoothstep(sweep - 0.90, sweep, angle)); // 两头淡入淡出成一缕开放的雾。
	float edge = 1.0 - smoothstep(0.63, 1.0, max(abs(local.x), abs(local.y))); // 雾尾离开几何前自然渐隐。
	float density = band * taper * mix(0.59, 1.0, smoothstep(0.23, 0.79, grain)); // 疏密变化随雾卷推进。
	vec3 tint = mix(vec3(0.65, 0.72, 0.77), vec3(0.91, 0.95, 0.98), density); // 卷腹略亮，从体表底雾中显出形状。
	COLOR = vec4(tint, COLOR.a * edge * dissolve * density * 0.68); // 肩臂边缘局部透亮，周围渐隐。
}
