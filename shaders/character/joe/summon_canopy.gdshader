shader_type canvas_item;
render_mode unshaded, blend_mix;

// 本块云层真实世界范围；只绘制裂口附近，不采屏幕。
uniform vec2 rect_origin = vec2(0.0);
// 当前可见局部矩形大小，不随屏幕建立离屏缓冲。
uniform vec2 rect_size = vec2(700.0, 334.0);
// 完整原演出秒数。
uniform float clock = 0.0;
// 特效仍以290世界像素为一倍，不随本体270缩小。
uniform float world_unit = 1.0;
// xy裂口中心、z开合、w固定相位；原四路用前四槽，额外道路沿同型扩。
uniform vec4 rifts[8];

// 无纹理随机格点，用于连续空间云体。
float cloud_hash(vec2 point) {
	point = fract(point * vec2(123.34, 456.21));
	point += dot(point, point + 45.32);
	return fract(point.x * point.y);
}
// 连续插值让宽云体保留暗部与翻卷，而非等亮折线。
float cloud_noise(vec2 point) {
	vec2 cell = floor(point); // 当前空间格。
	vec2 fraction = fract(point); // 格内权重。
	fraction = fraction * fraction * (3.0 - 2.0 * fraction);
	return mix(mix(cloud_hash(cell), cloud_hash(cell + vec2(1.0, 0.0)), fraction.x),
		mix(cloud_hash(cell + vec2(0.0, 1.0)), cloud_hash(cell + vec2(1.0)), fraction.x), fraction.y);
}
// 保留三个固定频段；同一个云体场供所有裂口共用，不按柱数增加噪声采样。
float cloud_fbm(vec2 point) {
	float density = cloud_noise(point) * 0.55; // 大块云团。
	point = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * point * 2.07 + vec2(13.7);
	density += cloud_noise(point) * 0.29;
	return density + cloud_noise(point * 2.13 + vec2(7.1)) * 0.16;
}
void fragment() {
	vec2 world = rect_origin + UV * rect_size; // 与原真实世界裂口同坐标。
	vec2 q = world / max(world_unit, 0.25); // 原特效世界比例。
	float large = cloud_fbm(q * 0.010 + vec2(clock * 0.26, -clock * 0.48)); // 更宽的主云团，仍保留全部三个空间频段。
	float folded = cloud_fbm(q * 0.025 + vec2(large * 2.8, clock * 0.57)); // 团块内部翻卷，不用云体等值线描边。
	float fracture = cloud_noise(q * 0.105 + vec2(clock * 0.55, -clock * 1.35)); // 裂隙短段和细雾共用原细节频段。
	float cloud = 0.0; // 四路联合的主云体，避免重叠时累加成白色顶盖。
	float haze = 0.0; // 向下过渡到柱内的宽散射。
	float backlight = 0.0; // 各裂口藏在云后的局部蓝光，不是两条平行白边。
	float height_sum = 0.0; // 局部裂隙高度的加权和，仅生成一条连续云内破口。
	float weight_sum = 0.0; // 当前横向位置上有效裂口的总权重。
	float coverage = 0.0; // 当前像素附近最强开合，控制唯一裂隙的两端。
	for (int index = 0; index < 8; index++) { // 固定有界槽，原四路仅四项有效。
		vec4 rift = rifts[index]; // 真实裂口与原开合。
		if (rift.z <= 0.003) { continue; }
		vec2 p = (world - rift.xy) / max(world_unit, 0.25); // 裂口局部世界像素。
		float side = abs(p.x) / 238.0; // 云体向两侧展开，内部纹理仍按世界尺度采样。
		float spread = exp(-side * side * side * side); // 连续柔边。
		float body_distance = (p.y + 6.0 + (folded - 0.5) * 68.0) / (53.0 + large * 45.0); // 厚云团沿纵深互相遮挡。
		float body = exp(-body_distance * body_distance) * (0.36 + smoothstep(0.16, 0.80, large) * 0.80); // 大片有明暗的冷蓝云体承担主体读形。
		float mist_distance = (p.y - 42.0 - (folded - 0.5) * 44.0) / 113.0; // 向柱内垂下的非均匀雾气。
		float mist = exp(-mist_distance * mist_distance - side * side * 0.42) * (0.46 + folded * 0.54); // 云与柱不留下横向硬接缝。
		float lamp = exp(-p.x * p.x / 12600.0 - (p.y - 26.0) * (p.y - 26.0) / 7200.0); // 每道真实裂口内部有限的散射核。
		float weight = spread * rift.z; // 同一组裂口只贡献一条主破口，不叠加成多条白色蚯蚓。
		cloud = max(cloud, body * spread * rift.z);
		haze = max(haze, mist * weight);
		backlight = max(backlight, lamp * (0.48 + folded * 0.52) * rift.z);
		height_sum += rift.y / max(world_unit, 0.25) * weight;
		weight_sum += weight; coverage = max(coverage, weight);
	}
	float cell = floor(q.x / 38.0); // 裂隙的固定折点，分段直线而非平滑白色描边。
	float jagged = mix(cloud_hash(vec2(cell, 9.7)), cloud_hash(vec2(cell + 1.0, 9.7)), fract(q.x / 38.0)); // 不随显示帧随机跳动。
	float seam = q.y - height_sum / max(weight_sum, 0.001) - (jagged - 0.5) * 54.0 - (large - 0.5) * 18.0; // 联合云体内的一条开口。
	float interruption = smoothstep(0.34, 0.68, fracture + folded * 0.18); // 原细节场露出少量较连贯热芯，连续蓝云仍承担主体。
	float flash = 0.38 + 0.62 * pow(max(0.0, sin(clock * 12.7)), 6.0); // 短促云内放电，避免整片顶盖常白。
	float hot = exp(-seam * seam / 8.8) * interruption * flash * coverage; // 约三像素半宽的局部白芯，不沿每根柱重复云唇。
	float branch_cell = floor((q.x + 27.0) / 154.0); // 全云共用稀疏分枝槽，不按四道柱重复生成。
	float branch_seed = cloud_hash(vec2(branch_cell, 27.3)); // 固定空间种子，分枝不会随显示帧乱跳。
	float branch_u = fract((q.x + 27.0) / 154.0); // 槽内横向进度，限定每枝约九十像素。
	float branch_progress = clamp((branch_u - 0.17) / 0.57, 0.0, 1.0); // 零处连到主白芯，之后向云内分开。
	float branch_side = mix(-1.0, 1.0, step(0.5, fract(branch_seed * 7.13))); // 两侧错开的真实分叉，避免第二条平行描边。
	float branch_gate = smoothstep(0.14, 0.20, branch_u) * (1.0 - smoothstep(0.70, 0.79, branch_u)); // 枝根和枝梢均短程羽化。
	branch_gate *= smoothstep(0.32, 0.64, branch_seed); // 只让少量固定槽显露，保留云体暗部。
	float branch_offset = branch_progress * (28.0 + branch_seed * 42.0 + (fracture - 0.5) * 9.0); // 借用原细节场折转，枝梢向外散开。
	float branch_distance = seam - branch_side * branch_offset; // 根部与同一破口相接，不能形成悬浮平行电线。
	float branch_light = branch_gate * flash * coverage; // 完全沿用原放电峰值相位和裂口开合。
	hot += exp(-branch_distance * branch_distance / mix(4.8, 1.1, branch_progress)) * branch_light * 0.86;
	float glow = exp(-seam * seam / 620.0) * coverage * (0.32 + flash * 0.18); // 破口的光先照亮厚云，再显露局部热芯。
	glow += exp(-branch_distance * branch_distance / 180.0) * branch_light * 0.14; // 分枝仅照亮身旁一小团蓝雾，不均匀抬亮整块云。
	float border = smoothstep(0.0, 0.035, UV.x) * (1.0 - smoothstep(0.965, 1.0, UV.x)); // 局部矩形水平柔边。
	border *= smoothstep(0.0, 0.08, UV.y) * (1.0 - smoothstep(0.84, 1.0, UV.y)); // 下垂云缘没有矩形硬裁切。
	float shade = clamp(large * 0.64 + folded * 0.42, 0.0, 1.0); // 云团背光和内照明共用连续密度场。
	vec3 body_color = mix(vec3(0.055, 0.12, 0.23), vec3(0.30, 0.49, 0.70), shade); // 主体始终是冷蓝体积，灰白仅留给瞬时热芯。
	vec3 radiance = body_color + vec3(0.26, 0.53, 0.94) * (haze * 0.16 + backlight * 0.45 + glow * 0.65);
	radiance += vec3(0.90, 0.98, 1.0) * hot * 2.75; // 把白芯反差放回短电光，云体与宽柱的主体亮度不变。
	float cloud_opacity = clamp(cloud * 0.52 + haze * 0.20 + backlight * 0.10 + glow * 0.12, 0.0, 0.82); // 原连续蓝云的密度权重与遮盖上限保持不变。
	float opacity = clamp(cloud_opacity + hot * 0.46, 0.0, 0.88) * border; // 仅局部热芯增强遮盖，避免暖底吞掉细分枝。
	COLOR = vec4(radiance, opacity);
}
