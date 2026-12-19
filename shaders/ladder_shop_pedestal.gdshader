// 染光、软阴影和涟漪限定在石台一带，按画布设计像素布置。
shader_type canvas_item;
render_mode unshaded;

uniform vec2 stage_size; // 光场矩形的设计尺寸。
uniform vec2 item_center; // 展品中心相对光场左上角的位置。
uniform vec2 pedestal; // 石台台面相对光场左上角的位置。
uniform vec4 accent : source_color = vec4(0.79, 0.90, 1.0, 1.0); // 和展品同步的染光颜色。
uniform float reveal : hint_range(0.0, 1.0) = 1.0; // 选中货品后的涟漪进度。
uniform float receipt : hint_range(0.0, 1.0) = 1.0; // 兑换成功的两道暖金涟漪进度。

const vec2 TABLE_EXTENT = vec2(103.0, 24.0); // 台面染光的高斯半径，也覆盖较窄的阴影。
const vec2 MOTE_EXTENT = vec2(3.2, 5.4); // 光点在画布坐标中的高斯半径。
const float LIGHT_TAIL = 4.0; // 两倍高斯半径外的贡献低于一个 8 位色阶的百分之一。
varying flat vec3 light_phase; // 选货、到账、呼吸强度在整张光场内一致。
varying flat vec4 orbit_axes; // 两道逆向光弧分别以单位方向传给片元。
varying flat vec3 mote_light[6]; // 光点中心与强度每个顶点计算一次。

// offset 为到光心的距离，extent 分别规定两个方向上的扩散范围。
float falloff(vec2 offset, vec2 extent) {
	vec2 p = offset / extent; // 在设计空间把圆形光斑压合到台面的透视。
	return exp(-3.3 * dot(p, p));
}

// distance 为到光纹中心的有符号距离，softness 随屏幕像素覆盖率变化。
float filament(float distance, float softness) {
	return 1.0 - smoothstep(0.65, 0.65 + softness, abs(distance));
}

void vertex() {
	light_phase = vec3(sin(PI * reveal), sin(PI * receipt), 0.5 + 0.5 * sin(TIME * 1.15));
	float lead_angle = TIME * 0.92; // 主环沿正方向移动。
	float tail_angle = -(TIME * 0.68 + 1.0); // 外环沿反向移动并保持原相差。
	orbit_axes = vec4(cos(lead_angle), sin(lead_angle), cos(tail_angle), sin(tail_angle));
	float mote_gain = 0.34 + 0.42 * light_phase.x + 0.55 * light_phase.y; // 当前台面事件对光点的共同增益。
	for (int index = 0; index < 6; index++) {
		float seed = float(index); // 保留六颗光点的间隔与原有运动范围。
		float life = fract(TIME * 0.22 + seed * 0.618); // 光点在回到起点之前已经隐去。
		float side = step(0.5, fract(seed * 0.5)) * 2.0 - 1.0; // 在展品两侧交替分布。
		vec2 path = item_center + vec2(side * (71.0 + 4.8 * seed + 8.0 * life), 69.0 - 145.0 * life); // 从台面升入背光。
		mote_light[index] = vec3(path, sin(PI * life) * mote_gain);
	}
}

// 只在可能点亮的位置求高斯，point 为光场中的设计坐标。
float motes_at(vec2 point) {
	vec2 spread = abs(point - item_center); // 两个窄条覆盖完整轨迹及高斯可见范围。
	if (spread.x < 64.0 || spread.x > 110.0 || spread.y > 88.0) {
		return 0.0;
	}
	float light = 0.0; // 最多六颗光点叠加。
	for (int index = 0; index < 6; index++) {
		vec2 p = (point - mote_light[index].xy) / MOTE_EXTENT; // 归一化以保留光点纵向拉伸。
		float distance_sq = dot(p, p); // 到该光点的高斯距离平方。
		if (distance_sq < LIGHT_TAIL) {
			light += exp(-3.3 * distance_sq) * mote_light[index].z;
		}
	}
	return light;
}

// [83, 93] 设计像素内的刻点使用倍角恒等式；direction_x 是光纹方向的横向分量。
float tick_marks(float direction_x) {
	float cosine = direction_x; // 依次得到 2、4、8、16 倍角的余弦。
	for (int step_index = 0; step_index < 4; step_index++) {
		cosine = 2.0 * cosine * cosine - 1.0;
	}
	return smoothstep(0.82, 0.98, cosine);
}

void fragment() {
	vec2 point = UV * stage_size; // 保持整体缩放时的光路比例。
	vec2 ground = point - pedestal; // 光纹中心固定在台面上。
	vec2 ellipse = ground * vec2(1.0, 5.4); // 圆纹贴合石台透视。
	float radius = length(ellipse); // 光环半径，单位为设计像素。
	float softness = max(0.9, fwidth(radius) * 0.68); // 分支前计算，保持椭圆边缘的像素覆盖率。
	float entering = light_phase.x; // 揭幕光只在换货期间出现。
	float receiving = light_phase.y; // 暖金只随到账回响出现。
	float breath = light_phase.z; // 台面染光的舒缓节拍。
	float etched = 0.0; // 两道常驻光纹及中间刻点。
	float rim_width = 0.65 + softness; // 光纹强度非零的最大径向偏差。
	if (radius > 80.0 - rim_width && radius < 94.0 + rim_width) {
		vec2 direction = normalize(ellipse + vec2(0.0001, 0.0)); // 直接从椭圆方向求光弧相位。
		float orbit = pow(clamp(0.5 + 0.5 * dot(direction, orbit_axes.xy), 0.0, 1.0), 9.0); // 主环高光。
		float tracer = pow(clamp(0.5 + 0.5 * dot(direction, orbit_axes.zw), 0.0, 1.0), 13.0); // 外圈高光。
		etched = filament(radius - 80.0, softness) * (0.19 + 0.54 * orbit);
		etched += filament(radius - 94.0, softness) * (0.08 + 0.36 * tracer);
		if (radius > 83.0 && radius < 93.0) {
			float tick_band = smoothstep(83.0, 86.0, radius) * (1.0 - smoothstep(90.0, 93.0, radius)); // 刻点位于两环之间。
			etched += tick_marks(direction.x) * tick_band * (0.12 + 0.29 * orbit + 0.29 * entering);
		}
	}
	float incoming = 0.0; // 换货时推开的冷色涟漪。
	if (reveal < 1.0) {
		incoming = filament(radius - mix(30.0, 108.0, reveal), softness + 1.55) * entering * 0.80;
	}
	float gold = 0.0; // 到账时的两道暖金涟漪。
	if (receipt < 1.0) {
		gold = filament(radius - mix(31.0, 128.0, receipt), softness + 1.8) * receiving * 0.96;
		gold += filament(radius - mix(12.0, 105.0, receipt), softness + 0.85) * receiving * 0.46;
	}
	float shadow = 0.0; // 物品和台面之间的接触层次。
	float base = 0.0; // 台面受展品照亮的范围。
	vec2 p = ground / TABLE_EXTENT; // 台面光强仅在椭圆覆盖范围求值。
	float table_distance_sq = dot(p, p); // 台面光与较窄的阴影共享支撑范围。
	if (table_distance_sq < LIGHT_TAIL) {
		shadow = falloff(ground, vec2(92.0, 20.0)) * 0.29;
		base = exp(-3.3 * table_distance_sq) * (0.15 + 0.09 * breath);
	}
	float halo = falloff(point - item_center, vec2(150.0, 138.0)) * (0.24 + 0.09 * breath + 0.16 * entering); // 展品背后的柔光。
	float motes = motes_at(point); // 展品外侧渐隐的微光。
	float light = halo + base + etched + incoming + motes; // 冷暖光源分别合成，维持原画的色彩。
	vec3 glow = mix(accent.rgb, vec3(0.89, 0.96, 1.0), clamp(0.62 * (etched + incoming + motes), 0.0, 0.72)); // 细光纹比环境染光更接近白色。
	vec3 color = vec3(0.035, 0.087, 0.10) * shadow + glow * light + vec3(1.0, 0.83, 0.48) * gold; // 最后转回常规透明混合。
	float weight = shadow + light + gold; // 透明区在光场矩形边缘自然收尽。
	COLOR = vec4(color / max(weight, 0.0001), clamp(weight, 0.0, 1.0));
}
