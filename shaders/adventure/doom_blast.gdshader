// 毁灭菇爆心的局部光、贴地冲击波和上升烟云，共用一张透明面片。
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://shaders/adventure/doom_promotion_palette.gdshaderinc"

// X 是引爆后的战斗秒数，Y 是每次爆炸独立的气流初相。
instance uniform vec2 motion = vec2(0.0);
// 靠近战场上沿时，略压低烟冠以保留上卷轮廓；只影响烟层。
instance uniform float headroom = 1.0;
// 透明值保留原爆炸；转职色跟随每次爆炸实例。
instance uniform vec4 promotion_dye : source_color = vec4(0.0);
// 底图刻意全透明，先在顶点阶段单独保留画布的调色与透明度。
varying vec4 tint;
// 从面片左上角换算到地面爆心，局部像素不依赖底图尺寸或采样坐标。
varying vec2 blast_point;

void vertex() {
	tint = COLOR;
	blast_point = VERTEX - vec2(360.0, 390.0);
}

// [param cell] 对应程序噪声的格点，不依赖额外贴图。
float hash_cell(vec2 cell) {
	vec3 lattice = fract(vec3(cell.xyx) * 0.1031); // 混合坐标的三个分量。
	lattice += dot(lattice, lattice.yzx + 33.33);
	return fract((lattice.x + lattice.y) * lattice.z);
}

// 取 [param point] 处连续的值噪声，供烟层扭曲和卷边共用。
float noise_field(vec2 point) {
	vec2 cell = floor(point); // 四个取样点所在的噪声格。
	vec2 blend = fract(point); // 格内坐标，平滑后没有格线跳变。
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(
		mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), blend.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + vec2(1.0, 1.0)), blend.x),
		blend.y);
}

// 将预乘透明度的 [param front] 叠在 [param back] 上。
vec4 over_layer(vec4 back, vec4 front) {
	return front + back * (1.0 - front.a);
}

// 生成单层预乘颜色，避免半透明烟边产生黑边。
vec4 pigment(vec3 color, float opacity) {
	return vec4(color * opacity, opacity);
}

// 计算 [param point] 对椭球烟团的覆盖值和来自左下爆心的受光量。
vec2 puff(vec2 point, vec2 center, vec2 radius) {
	vec2 normal = (point - center) / radius; // 椭球截面上相对烟团中心的方向。
	float volume = 1.0 - dot(normal, normal); // 零等值线为烟团外缘。
	float depth = sqrt(max(volume, 0.0)); // 用椭球前表面的深度模拟卷层鼓起。
	float lighting = 0.14 + normal.y * 0.49 - normal.x * 0.24 + depth * 0.54; // 爆心照亮烟团底部。
	return vec2(volume, clamp(lighting, 0.0, 1.0));
}

// 合并 [param a] 和 [param b] 的轮廓，保留两团相接时的明暗折层。
vec2 join_puffs(vec2 a, vec2 b) {
	float overlap = max(0.0, 1.0 - abs(a.x - b.x) / 0.42); // 仅在轮廓相近处圆滑过渡。
	float lighting = mix(a.y, b.y, smoothstep(-0.37, 0.37, b.x - a.x)); // 接缝处混合各自的受光。
	return vec2(max(a.x, b.x) + overlap * overlap * 0.105, lighting);
}

// [param point] 为爆心局部像素，[param age] 为引爆后秒数，[param phase] 控制波前断口。
vec4 ground_pressure(vec2 point, float age, float phase) {
	if (age >= 0.58) {
		return vec4(0.0);
	}
	vec2 plane = (point - vec2(0.0, 2.0)) * vec2(1.0, 1.84); // 把棋盘的斜视椭圆还原成波前半径。
	float distance = length(plane * 0.125) * 8.0; // 先缩小再求长度，避免低精度设备对像素距离平方时溢出。
	float progress = clamp(age / 0.58, 0.0, 1.0); // 外推冲击波先快后慢。
	float edge = 9.0 + 260.0 * (1.0 - pow(1.0 - progress, 2.35)); // 主波前靠近常规爆炸的范围边缘。
	vec2 direction = plane / max(distance, 1.0); // 同一方向上的波段共享断口和起伏。
	float ripple = noise_field(direction * 5.0 + vec2(phase * 9.0, progress * 0.6)); // 让前沿长短和厚度不均匀。
	float front = distance - edge - (ripple - 0.5) * (17.0 + 24.0 * progress); // 带走向变化的波前偏移。
	float falloff = 1.0 - smoothstep(0.16, 1.0, progress); // 波压逐渐散入草坪。
	float wake_offset = (front + 16.0) / (19.0 + 12.0 * progress); // 主波之后被卷起的尘带宽度。
	float wake = exp(-wake_offset * wake_offset); // 尘带在前后两侧都柔和衰减。
	float rim = 1.0 - smoothstep(0.5, 4.0 + 6.0 * progress, abs(front)); // 波压最薄的发光边缘。
	float inner = 1.0 - smoothstep(0.5, 3.8, abs(front + 10.0 + 12.0 * ripple)); // 落在主波身后的断续亮纹。
	float lift = smoothstep(0.21, 0.69, ripple); // 断开的尘与光显出不同厚度。
	float horizon = mix(0.59, 1.0, smoothstep(-0.53, 0.62, direction.y)); // 靠前的弧比烟云后方更清楚。
	float dust_breakup = noise_field(direction * 8.1 + vec2(front * 0.064, phase * 8.0)); // 尘带表面形成朝外掠过的碎纹。
	wake *= mix(0.53, 1.0, dust_breakup);

	vec4 dust = pigment(mix(vec3(0.17, 0.08, 0.23), vec3(0.44, 0.25, 0.43), lift), wake * falloff * mix(0.15, 0.59, lift) * horizon); // 灰紫尘带压住草坪局部颜色。
	vec3 violet = mix(vec3(0.40, 0.25, 0.62), vec3(1.0, 0.75, 0.91), lift); // 淡亮的高压边与暗紫断口。
	float shine = (rim * mix(0.12, 0.84, lift) + inner * 0.28 * lift) * falloff * horizon; // 双层光纹的合成透明度。
	return over_layer(dust, pigment(violet, shine));
}

// 烟云在 [param point] 的局部像素处上卷，再随 [param age] 扩散撕开；[param phase] 控制气流初相。
vec4 rising_plume(vec2 point, float age, float phase) {
	float fade = 1.0 - smoothstep(0.59, 1.73, age); // 暗烟需要留出消散时间，战场随之恢复清晰。
	if (fade <= 0.0 || abs(point.x) > 290.0 || point.y > 64.0) {
		return vec4(0.0);
	}

	float opening = 1.0 - exp(-10.2 * age); // 上冲时快速撑开的云体比例。
	float breaking = smoothstep(0.37, 1.38, age); // 降温后使烟边和内部一起散开。
	float height = 24.0 + 149.0 * (1.0 - exp(-7.0 * age)) + 55.0 * (1.0 - exp(-1.65 * age)); // 快速抬升后缓慢上浮，单位为像素。
	float cap_open = 1.0 - exp(-9.3 * max(age - 0.028, 0.0)); // 热柱先冲起，云冠稍晚向外卷。
	float cap_width = (0.20 + 0.80 * cap_open) * (1.0 + age * 0.17); // 后期帽檐继续横向舒展。
	if (point.y < -height - 140.0 || abs(point.x) > max(160.0, cap_width * 206.0 + 42.0)) {
		return vec4(0.0);
	}
	vec2 sample_point = point * vec2(0.019, 0.024) + vec2(phase * 11.0 - age * 0.45, age * 3.6); // 噪声纹理沿烟柱上行。
	float roll = noise_field(sample_point); // 大块气流的走势。
	float curl = noise_field(sample_point * 1.18 + vec2(19.7, 4.1)); // 升流两轴错开，避免对角线起皱。
	float creases = noise_field(sample_point * 2.37 + vec2(roll * 1.1, curl * 0.9)); // 烟团内圈的翻卷与褶皱。
	float grit = noise_field(sample_point * 5.16 + vec2(6.1, roll * 1.5)); // 小尺度烟边和热纹。
	vec2 displaced = point + (vec2(roll, curl) - 0.5) * mix(24.0, 48.0, breaking) + vec2(0.0, (creases - 0.5) * 17.0); // 撕开的尾烟扰动更宽。
	vec2 crown = (displaced - vec2(age * mix(-11.0, 14.0, phase), -height)) / vec2( // 上层宽而扁，并随冲出时的气流轻微偏移。
		cap_width, (0.36 + 0.64 * opening) * (1.0 + age * 0.095));

	vec2 cap = puff(crown, vec2(-109.0 - breaking * 13.0, 8.0 + breaking * 19.0), vec2(63.0, 40.0)); // 左侧向下卷的云沿。
	cap = join_puffs(cap, puff(crown, vec2(-70.0, -19.0), vec2(72.0, 50.0)));
	cap = join_puffs(cap, puff(crown, vec2(-4.0, -34.0), vec2(80.0, 59.0)));
	cap = join_puffs(cap, puff(crown, vec2(67.0, -12.0), vec2(77.0, 51.0)));
	cap = join_puffs(cap, puff(crown, vec2(122.0 + breaking * 18.0, 16.0 - breaking * 22.0), vec2(48.0, 35.0)));
	cap = join_puffs(cap, puff(crown, vec2(-53.0 - breaking * 9.0, 24.0), vec2(61.0, 34.0)));
	cap = join_puffs(cap, puff(crown, vec2(42.0, 28.0), vec2(77.0, 30.0)));

	float throat = mix(15.0, 48.0, opening); // 把上升柱和横向云顶区分开。
	vec2 column = puff(displaced, vec2(-9.0, -height * 0.23), vec2(throat * 0.80, height * 0.31)); // 最先脱离地面的柱脚。
	column = join_puffs(column, puff(displaced, vec2(13.0, -height * 0.50), vec2(throat * 0.78, height * 0.36)));
	column = join_puffs(column, puff(displaced, vec2(-13.0, -height * 0.73), vec2(throat, height * 0.31)));
	column.x -= breaking * 0.39;
	float spread = 0.28 + 0.72 * opening; // 余烟贴地向两侧摊开。
	vec2 low = displaced / vec2(spread * 1.16, 0.68 + 0.32 * spread); // 地面的三团烟保持低矮。
	vec2 skirt = puff(low, vec2(-68.0, 1.0), vec2(52.0, 25.0)); // 临近爆心的尘壳与原有弹坑错层。
	skirt = join_puffs(skirt, puff(low, vec2(-4.0, -9.0), vec2(67.0, 34.0)));
	skirt = join_puffs(skirt, puff(low, vec2(68.0, 7.0), vec2(53.0, 24.0)));
	skirt.x -= smoothstep(0.24, 0.96, age) * 0.86;
	vec2 field = join_puffs(join_puffs(column, skirt), cap); // 同一色域里叠出地面、云柱和冠部。

	float texture_depth = (roll - 0.5) * 0.56 + (creases - 0.5) * 0.39 + (grit - 0.5) * 0.21; // 大褶、细褶和碎边共同改变烟层厚度。
	float density = field.x + texture_depth * mix(0.65, 1.1, breaking) - breaking * 0.22; // 解体时出现透光缝隙。
	float opacity = smoothstep(-0.11, 0.24 + breaking * 0.29, density) * fade * smoothstep(0.0, 0.11, age); // 边界从薄烟过渡到厚烟。
	float tone = smoothstep(0.02, 0.98, field.y * 0.76 + clamp(field.x, 0.0, 1.0) * 0.18 + texture_depth * 0.34); // 让各团暗腹与受光侧有独立起伏。
	float rim = smoothstep(-0.11, 0.10, density) * (1.0 - smoothstep(0.17, 0.43, density)); // 稀薄烟边接到较浅的冷紫。
	vec3 soot = mix(vec3(0.075, 0.036, 0.118), vec3(0.35, 0.25, 0.47), tone); // 炭黑紫与受光面之间的冷色渐层。
	soot += vec3(0.11, 0.074, 0.17) * rim * (0.29 + 0.71 * creases);

	float heat = 1.0 - smoothstep(0.043, 0.46, age); // 白热过去后，褶皱间的亮纹继续降温。
	vec2 heat_axis = (point + vec2(0.0, height * 0.25)) / vec2(131.0, 180.0); // 地面附近较热，云冠两翼先冷却。
	float exposure = heat * (0.30 + 0.70 * exp(-dot(heat_axis, heat_axis))); // 热光从爆心向外衰减。
	float folds = smoothstep(0.25, 0.93, tone * 0.72 + creases * 0.28); // 受光侧沿鼓起的烟层改变。
	float seams = (1.0 - smoothstep(0.019, 0.097, abs(creases - 0.63))) * smoothstep(0.38, 0.70, curl); // 小部分内焰透过狭长的卷缝。
	vec3 live_color = mix(vec3(0.56, 0.16, 0.55), vec3(1.0, 0.72, 0.76), folds); // 深梅紫到偏暖的反光。
	vec3 painted = mix(soot, live_color, exposure * (0.78 * folds + 0.13 * rim)); // 保留同时存在的热纹与深色烟腹。
	painted += vec3(0.28, 0.14, 0.22) * seams * folds * exposure;
	vec2 wisps = puff(crown, vec2(-144.0 - breaking * 18.0, -21.0 - breaking * 42.0), vec2(41.0, 15.0)); // 从左侧帽檐卷离的一缕轻烟。
	wisps = join_puffs(wisps, puff(crown, vec2(101.0 + breaking * 30.0, -41.0 - breaking * 29.0), vec2(35.0, 13.0)));
	float wisp_density = wisps.x + texture_depth * 1.39 - breaking * 0.39; // 比主云更快被气流撕碎。
	float wisp_alpha = smoothstep(-0.16, 0.67, wisp_density) * fade * smoothstep(0.14, 0.42, age) * 0.56; // 卷离后只留下半透明边缘。
	vec3 wisp_color = mix(vec3(0.154, 0.096, 0.22), vec3(0.43, 0.31, 0.55), wisps.y); // 冷却烟缕比主爆更冷。
	return over_layer(pigment(wisp_color, wisp_alpha), pigment(painted, opacity));
}

// 在 [param point] 绘制随 [param age] 衰减的白热首闪，[param phase] 使首闪边缘不规则。
vec4 detonation(vec2 point, float age, float phase) {
	float flash = 1.0 - smoothstep(0.022, 0.145, age); // 最亮的首闪只有几帧。
	float glare = 1.0 - smoothstep(0.034, 0.38, age); // 紫色余光比白芯宽且退得略慢。
	if (glare <= 0.0) {
		return vec4(0.0);
	}
	float spread = 1.0 - exp(-20.0 * age); // 先从爆点撕开，再回落到已经升起的烟里。
	vec2 center = point + vec2(0.0, 18.0 + 32.0 * spread); // 白芯从地面向烟柱底部窜起。
	float flicker = noise_field(center * 0.056 + vec2(phase * 9.0, age * 14.0)); // 白芯外轮廓有翻卷缺口。
	float bulb = length(center / vec2(33.0 + 40.0 * spread, 28.0 + 64.0 * spread)); // 独立控制爆心横向扩张和火柱高度。
	float core = (1.0 - smoothstep(0.21, 0.97, bulb + (flicker - 0.5) * 0.43)) * flash; // 局部白热，逐步露出云柱。
	float air_light = length(center / vec2(101.0 + 40.0 * spread, 78.0 + 23.0 * spread)); // 环绕内芯的软光范围。
	float ground_light = length((point + vec2(0.0, 3.0)) / vec2(165.0, 40.0)); // 足下扁平反光带。
	float halo = exp(-air_light * air_light * 3.0) * 0.67 * glare; // 高空的局部反射光。
	float ground_glint = exp(-ground_light * ground_light * 3.7) * 0.54 * glare; // 地面反光边缘柔和。
	vec4 aura = pigment(vec3(0.72, 0.33, 0.81), max(halo, ground_glint)); // 只给爆点附近着色。
	vec3 hot = mix(vec3(0.91, 0.43, 0.84), vec3(1.0, 0.96, 0.88), smoothstep(0.12, 0.82, core)); // 最热区域的暖白核心。
	return over_layer(aura, pigment(hot, core));
}

void fragment() {
	vec2 point = blast_point; // 以地面爆心为原点的局部像素。
	float age = motion.x; // 由脚本用战斗时间推进，暂停时静止。
	float phase = motion.y; // 单次爆炸内固定，不随每帧刷新。
	vec4 layers = ground_pressure(point, age, phase); // 先绘制烟背后的地面波前。
	float room = clamp(headroom, 0.43, 1.0); // 与起爆脚本的范围一致，实例参数缺失时也不除以零。
	vec2 smoke_point = point / vec2(sqrt(room), room); // 压低上沿烟冠时同步收拢两翼。
	layers = over_layer(layers, rising_plume(smoke_point, age, phase));
	layers = over_layer(layers, detonation(point, age, phase));
	if (promotion_dye.a > 0.0 && layers.a > 0.0) {
		// 光晕边缘的透明度可接近零，限制反预乘的除数，避免转职染色放大浮点误差。
		layers.rgb = doom_blast_palette(layers.rgb / max(layers.a, 0.0001), promotion_dye.rgb) * layers.a;
	}
	COLOR = vec4(layers.rgb * tint.rgb * tint.a, layers.a * tint.a);
}
