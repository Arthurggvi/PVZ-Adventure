## 南十字星与双子星的战场绘制；落格、分裂选靶和承伤点来自同一条原生时间轴。
extends RefCounted

## 透明星芒和过渡光丝共用的绘制批次。
const Ink = preload("res://scripts/adventure/skills/eve_starlight_draw.gd")
## 棋盘的四条实格方向；世界中各臂遵从真实格心的位置。
const AXES := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]
## 日间草地和雪地上的靛青背光。
const NIGHT_BLUE := Color("284b91")
## 十字短轴的银紫与长轴的蓝白区分。
const SHORT_ARM := Color("b7baff")
## 双子主星中稍领先的冷青。
const TWIN_COLD := Color("7debff")
## 沿同一路径并飞的暖橙主星。
const TWIN_WARM := Color("ffae83")
## 暖星芯接近象牙白，维持与冷星的色温差。
const TWIN_IVORY := Color("fff2d6")
## 四条子星轨迹分属两颗主星；同一主星的两条痕迹也各有辨识色。
const TWIN_TONES := [Color("79dcff"), Color("ffc779"), Color("72ffdf"), Color("ff9dc6")]

## 用 [param host] 提交 [param shots] 在战斗秒 [param clock] 的画面。
## [param board] 确认落格存活；[param twin] 区分主技和周期星，[param split_time] 对齐真实接触时刻。
static func draw(host: Node2D, shots: Array, clock: float, twin: bool, board: BoardRuntime, split_time: float) -> void:
	var art := Ink.new() # 一次施放无论命中几格，只提交一个透明批次。
	for shot: Variant in shots: # 按原生出场顺序叠放相继落下的星星。
		if not shot.done:
			var phase: float = (clock - shot.launch) / (shot.impact - shot.launch) # 接触前的归一化飞行时间。
			if phase >= 0.0 and phase < 1.0:
				if twin:
					_twin_fall(art, shot.origin, shot.aim, phase, shot.art_seed)
				else:
					shot.cross_flight.draw(art, phase)
		elif not shot.impact_cells.is_empty():
			var age: float = clock - shot.impact # 触地时间来自实际结算。
			if twin:
				var approach: Vector2 = (shot.landing - _fall_path(shot.origin, shot.landing, 0.975)).normalized() # 双星和分裂承接坠落切线。
				_twins(art, shot.landing, approach, shot.split_ends, shot.split_ids, shot.split_recipients, age,
					split_time, shot.art_seed)
			else:
				shot.cross_flight.afterglow(art, age, shot.impact - shot.launch)
				_cross(art, shot.landing, shot.impact_address, shot.impact_cells, board, age, shot.art_seed)
	art.submit(host)

## 在 [param origin] 与 [param target] 间查询可见弧线；[param phase] 为飞行比例，1.0 严格到达实际落格中心。
static func _fall_path(origin: Vector2, target: Vector2, phase: float) -> Vector2:
	var entry: Vector2 = origin.lerp(target, 0.25) + Vector2(-29.0, 0.0) # 飞行从斜上方进入。
	var flight: float = phase * (0.55 + 0.45 * phase) # 下半程加速。
	return entry.lerp(target, flight) + Vector2(-49.0, 22.0) * sin(phase * PI)

## 给以 [param direction] 飞行的双星返回横向半距及少许纵向错位，坐标以世界像素计。
static func _twin_offset(direction: Vector2) -> Vector2:
	return direction.orthogonal() * 20.5 + direction * 5.0

## 在 [param center] 两侧为 [param art] 绘制双星。[param direction] 是共同切线，
## [param scale] 缩放星身和晕圈，[param opacity] 调节整对星的亮度。
static func _twin_pair(art: Ink, center: Vector2, direction: Vector2, scale: float, opacity: float) -> void:
	var separation: Vector2 = _twin_offset(direction) # 主星之间保留清楚的间隙。
	var cold: Vector2 = center + separation # 冷星稍领先。
	var warm: Vector2 = center - separation # 暖星沿同一条航迹并行。
	art.light(center, Vector2(44.0, 64.0) * scale, Color(Ink.ABYSS, opacity * 0.79), direction.angle())
	art.light(cold, Vector2(35.0, 29.0) * scale, Color(TWIN_COLD, opacity * 0.75), direction.angle())
	art.light(warm, Vector2(34.0, 27.0) * scale, Color(TWIN_WARM, opacity * 0.77), direction.angle())
	art.star(cold, Vector2(25.5, 18.5) * scale, direction.rotated(-0.35), TWIN_COLD, opacity, 0.44)
	art.star(warm, Vector2(22.0, 17.5) * scale, direction.rotated(0.28), TWIN_WARM, opacity, 0.49, TWIN_IVORY)

## 在 [param art] 中绘制从 [param origin] 飞向 [param target] 的星身和长尾。
## [param phase] 为飞行比例，[param seed_value] 固定各星的微光位置，双星保留两条冷暖并行流线。
static func _twin_fall(art: Ink, origin: Vector2, target: Vector2, phase: float, seed_value: int) -> void:
	var opacity: float = smoothstep(0.0, 0.095, phase) # 入场先亮尾尖，星体紧跟显形。
	if opacity <= 0.012:
		return
	var front: Vector2 = _fall_path(origin, target, phase) # 该点在最后一刻抵达落格。
	var direction: Vector2 = (front - _fall_path(origin, target, phase - 0.025)).normalized() # 星芒顺着飞行切线略倾斜。
	var setback: Vector2 = direction * 22.0 # 最长光芒落在星体前方。
	var head: Vector2 = front - setback # 主星光的几何中心。
	var normal: Vector2 = direction.orthogonal() # 柔光尾翼从运动中线向两侧卷开。
	var separation: Vector2 = _twin_offset(direction) # 双星的两道尾根和两颗真星精确接合。
	var twist: float = float(seed_value % 41) * 0.15 + phase * 6.4 # 保持每颗星的流线稳定而有变化。
	var tail_phase: float = phase - 0.44 # 尾尖取更早时刻的位置，可越出画面。
	var prior: Vector2 = _fall_path(origin, target, tail_phase) - setback # 同一路径上的第一个尾截面。
	var prior_bend: Vector2 = Vector2.ZERO # 前一截面的侧向卷曲。
	for index: int in range(1, 13): # 固定十二段，颤动不依赖帧数和战斗随机流。
		var progress: float = float(index) / 12.0 # 从尾尖到星体。
		var previous: float = float(index - 1) / 12.0 # 前一截面的宽度与亮度位置。
		var at: Vector2 = _fall_path(origin, target, lerpf(tail_phase, phase, progress)) - setback # 未加卷曲的尾部中线。
		var bend: Vector2 = normal * sin(progress * PI) * sin(progress * 4.7 + twist) * 19.0 # 只在中段扬起流线。
		var prior_intensity: float = opacity * previous * previous # 细尾从后向前平滑增亮。
		var intensity: float = opacity * progress * progress # 当前尾身在星体附近最亮。
		var trail_width: float = 72.0 # 双星共用较宽而透明的空气层。
		art.stroke(prior, at, 3.0 + trail_width * previous, 3.0 + trail_width * progress,
			Color(Ink.ABYSS, prior_intensity * 0.64), Color(NIGHT_BLUE, intensity * 0.79))
		var from_pair: Vector2 = separation * previous + prior_bend * 0.63 # 两道光缕在远端并轨。
		var to_pair: Vector2 = separation * progress + bend * 0.63 # 靠近主星时露出两条独立色带。
		art.stroke(prior + from_pair, at + to_pair, 1.5 + 37.0 * previous, 1.5 + 37.0 * progress,
			Color(NIGHT_BLUE, prior_intensity * 0.72), Color(TWIN_COLD, intensity * 0.94))
		art.stroke(prior - from_pair, at - to_pair, 1.0 + 30.0 * previous, 1.0 + 30.0 * progress,
			Color(TWIN_TONES[3], prior_intensity * 0.61), Color(TWIN_WARM, intensity * 0.96))
		art.stroke(prior + from_pair, at + to_pair, 0.8 + 6.0 * previous, 0.8 + 6.0 * progress,
			Color(TWIN_COLD, prior_intensity * 0.77), Color(Ink.MOON, intensity * 0.92))
		art.stroke(prior - from_pair, at - to_pair, 0.8 + 5.0 * previous, 0.8 + 5.0 * progress,
			Color(TWIN_WARM, prior_intensity * 0.77), Color(TWIN_IVORY, intensity * 0.92))
		if index % 2 != 0:
			var noise: float = Ink.sample(index, seed_value) # 只为这颗星的固定装饰采样。
			var drift: Vector2 = normal * (noise - 0.5) * (91.0 - 32.0 * progress) + bend # 小星洒在边丝外。
			var spark: Vector2 = at + drift # 漂浮光屑取同一尾部历史位置。
			var tint: Color = TWIN_COLD if index % 4 == 1 else TWIN_WARM # 色温来自各自尾迹。
			var flash: float = opacity * (0.24 + progress * 0.63) # 不压过主星的尾后小颗粒。
			art.stroke(spark - direction * lerpf(5.0, 24.0, noise), spark, 0.8, 2.7, Color(tint, 0.0), Color(tint, flash))
			art.star(spark, Vector2(2.8 + noise * 4.8, 2.0 + noise * 2.6), direction.rotated(noise), tint, flash)
		prior = at
		prior_bend = bend
	_twin_pair(art, head, direction, 1.0, opacity)

## 返回 [param rect] 内沿单位 [param axis] 从格心到边缘的距离，留极小像素边避开缺格。
static func _edge_reach(rect: Rect2, axis: Vector2) -> float:
	return minf(rect.size.x * 0.493 / maxf(absf(axis.x), 0.01), rect.size.y * 0.493 / maxf(absf(axis.y), 0.01))

## 在 [param art] 中以 [param center] 和实际 [param address] 建立一幅长短轴十字星图。
## [param cells] 来自真实触地事件，[param board] 检查实格仍存在；[param age] 从触地起算，[param seed_value] 固定余光。
static func _cross(art: Ink, center: Vector2, address: Vector2i, cells: Array[PlantCell],
		board: BoardRuntime, age: float, seed_value: int) -> void:
	if age < 0.0 or age >= 0.6:
		return
	var grid: Dictionary[Vector2i, PlantCell] = {} # 路径只取实际命中且仍在场的实格。
	for cell: PlantCell in cells: # 记录相对落点的地址，以便识别连通性。
		if CharacterSkillTargetQuery.is_live_grid_cell(board, cell):
			grid[cell.row_col - address] = cell
	var center_cell: PlantCell = grid.get(Vector2i.ZERO) # 每个中心半臂都从同一真实格出发。
	if center_cell == null:
		return
	var center_rect: Rect2 = center_cell.get_global_rect() # 两个扩张弧圈的最大半径不超过此格边。
	for key: Vector2i in AXES: # 四个方向按棋盘的实际位置映射到演出。
		var adjacent: PlantCell = grid.get(key) # 不补往空边发射的星图线。
		if adjacent == null:
			continue
		var axis: Vector2 = (adjacent.get_global_rect().get_center() - center).normalized() # 贴合当前场景的格心排列。
		_spoke(art, center, center + axis * _edge_reach(center_rect, axis), axis, age, false)
	for offset: Vector2i in grid: # 缺格阻断连接；后续实格只留下自身范围内的星光。
		if offset == Vector2i.ZERO:
			continue
		var cell: PlantCell = grid[offset] # 现在要描绘的实格。
		var step := Vector2i(signi(offset.x), signi(offset.y)) # 从该格沿此方向继续向外。
		var rank: int = maxi(absi(offset.x), absi(offset.y)) # 半臂位置决定亮起的先后。
		var bounds: Rect2 = cell.get_global_rect() # 星线和端星的位置服从真实世界格。
		var position: Vector2 = bounds.get_center() # 坡地或替换后的格使用自己的坐标。
		var inner: PlantCell = grid.get(offset - step) # 不画跨过缺格的连线。
		var anchor: Vector2 = inner.get_global_rect().get_center() if inner != null else center # 断开时只取向心方位。
		var axis: Vector2 = (position - anchor).normalized() # 对齐真实相邻的格心。
		var reach: float = _edge_reach(bounds, axis) # 当前格两侧的安全范围。
		var terminal: bool = not grid.has(offset + step) # 每个实际终端格点亮一个端星。
		var vertical: bool = absf(axis.y) > absf(axis.x) # 天轴沿画面纵向比横向延伸得更远。
		var extension: float = (0.76 if axis.y < 0.0 else 0.32) if vertical else (-0.28 if axis.x < 0.0 else 0.13) # 让四臂长短有别，同时留在末格内。
		var start: Vector2 = position - axis * reach * (1.0 if inner != null else 0.54) # 孤立实格只画内部的短线。
		var finish: Vector2 = position + axis * reach * (extension if terminal else 1.0) # 实际端星沿该臂滑到指定位置。
		_spoke(art, start, finish, axis, age - 0.042 * rank, terminal)
	_cross_pulse(art, center, center_rect.size * 0.5, age, seed_value)

## 为 [param art] 绘制实际格内从 [param start] 到 [param finish] 的星图线。
## [param axis] 决定长短轴；[param age] 为本段秒数，[param terminal] 标记真实路段的最远端。
static func _spoke(art: Ink, start: Vector2, finish: Vector2, axis: Vector2, age: float, terminal: bool) -> void:
	if age < 0.0 or age >= 0.46:
		return
	var long_axis: bool = absf(axis.y) > absf(axis.x) # 长轴的焰宽及端星都略强。
	var tone: Color = Ink.FROST if long_axis else SHORT_ARM # 银紫短臂一眼能与冷蓝长轴分开。
	var width: float = 26.0 if long_axis else 19.0 # 链接附近保留足够的透明低色空气。
	var expand: float = smoothstep(0.0, 0.087, age) # 光沿格内通道传到端星再停住。
	var flash: float = 1.0 - smoothstep(0.09, 0.24, age) # 最明亮部分只保留接触初期。
	var fade: float = 1.0 - smoothstep(0.22, 0.46, age) # 同一幅星图随后整体退场。
	var at: Vector2 = start.lerp(finish, expand) # 当前波锋严格在已命中的实格内。
	var bright := Color(Ink.MOON, fade * (0.63 + flash * 0.34)) # 常亮星图线从白色退回本色。
	var dim := Color(tone, fade * (0.47 + flash * 0.39)) # 细线外层保留长短轴的色温。
	art.stroke(start, at, width, width * 0.88, Color(NIGHT_BLUE, fade * 0.67), Color(NIGHT_BLUE, fade * 0.62))
	art.stroke(start, at, width * 0.56, width * 0.46, dim, Color(tone, fade * 0.93))
	art.stroke(start, at, 2.4 + flash * 2.3, 2.4 + flash * 2.3, bright, Color(Ink.MOON, fade * 0.99))
	if terminal:
		var lit: float = smoothstep(0.068, 0.107, age) * fade # 端星只在星线到达时闪亮。
		var glow_size: float = (18.0 if long_axis else 14.5) * (1.0 + 0.18 * flash) # 主轴端星拥有更长的光芒。
		art.light(finish, Vector2(glow_size * 1.6, glow_size * 1.45), Color(Ink.ABYSS, lit * 0.83))
		art.light(finish, Vector2(glow_size * 1.35, glow_size), Color(tone, lit * 0.82))
		art.star(finish, Vector2(glow_size, glow_size * 0.68), axis, tone, lit, 0.42)

## 向 [param art] 加入 [param center] 处的中心白热星芒和地面两条脉冲弧。
## [param cell_radii] 为实格半径，[param age] 和 [param seed_value] 控制余光时序和相位。
static func _cross_pulse(art: Ink, center: Vector2, cell_radii: Vector2, age: float, seed_value: int) -> void:
	var shine: float = 1.0 - smoothstep(0.037, 0.23, age) # 中央的白热比端点更早收束。
	var grow: float = 1.0 - exp(-age * 10.0) # 地面弧光先快后慢。
	var ring_alpha: float = smoothstep(0.0, 0.04, age) * (1.0 - smoothstep(0.12, 0.36, age)) # 半格脉冲以下退场。
	var ring_size: Vector2 = cell_radii * Vector2(0.27 + grow * 0.59, 0.10 + grow * 0.34) # 地面透视使环纵向更浅。
	art.light(center, Vector2(75.0, 56.0), Color(Ink.ABYSS, shine * 0.81))
	art.light(center, Vector2(60.0, 51.0), Color(Ink.FROST, shine * 0.84))
	for wing: int in 2: # 稍错开的两道开放弧保持落点可见。
		var begin: float = -0.26 + float(wing) * PI # 分别显示星光扫过的背缘和前缘。
		var prior: Vector2 = center + Vector2.from_angle(begin) * ring_size # 弧光首点不遮住白热中心。
		for index: int in range(1, 9): # 每段圆弧八个固定截面。
			var progress: float = float(index) * 0.125 # 端部通过淡变向空气退场。
			var at: Vector2 = center + Vector2.from_angle(begin + 2.47 * progress) * ring_size # 在落地格内扩张。
			var arc_alpha: float = ring_alpha * sin(progress * PI) # 圆弧两翼淡出。
			art.stroke(prior, at, 5.5, 5.5, Color(Ink.ABYSS, arc_alpha * 0.75), Color(Ink.FROST, arc_alpha * 0.67))
			art.stroke(prior, at, 1.9, 2.6, Color(Ink.FROST, arc_alpha * 0.7), Color(Ink.MOON, arc_alpha * 0.95))
			prior = at
	art.star(center, Vector2(34.0 + grow * 14.0, 49.0 + grow * 8.0), Vector2.RIGHT, Ink.FROST, shine, 0.51)
	_sparks(art, center, age, seed_value, 1.0, Ink.MINT, Ink.FROST)

## 在 [param art] 中以 [param center] 为原点的短闪星屑；[param age] 用接触后的秒数，
## [param seed_value] 固定散布，[param scale] 缩放运动范围，[param cool] 与 [param warm] 为交错光色。
static func _sparks(art: Ink, center: Vector2, age: float, seed_value: int, scale: float,
		cool: Color, warm: Color) -> void:
	if age >= 0.42:
		return
	for index: int in 11: # 少量掠过的短星丝，保持和地面星图的层次差异。
		var elapsed: float = age - float(index % 4) * 0.009 # 近光和远光稍错开出现。
		if elapsed < 0.0:
			continue
		var roll: float = Ink.sample(index + 34, seed_value) # 固定亮度、散射速度和轨迹偏转。
		var heading: Vector2 = Vector2.from_angle(float(index) * TAU / 11.0 + roll * 0.38) # 圆周上各有一条稀疏光丝。
		var travel: float = 1.0 - exp(-elapsed * (7.1 + roll * 4.4)) # 开头扩散快，再缓缓收光。
		var at: Vector2 = center + (heading * (10.0 + travel * (32.0 + 45.0 * roll))
			+ Vector2(0.0, -elapsed * 48.0)) * scale # 星屑抬起后散向中心周围。
		var opacity: float = (0.56 + roll * 0.44) * (1.0 - smoothstep(0.064, 0.36, elapsed)) # 弱尾比星头略暗。
		var hue: Color = warm if index % 3 == 0 else cool # 每三条光丝换一束强调色。
		art.stroke(at - heading * (7.0 + roll * 18.0) * scale, at, 0.7, 2.7 * scale,
			Color(hue, 0.0), Color(hue, opacity * 0.91))
		art.star(at, Vector2(3.2 + roll * 5.2, 2.5 + roll * 3.4) * scale, heading, hue, opacity)

## 查询从 [param origin] 飞向 [param finish] 的第 [param index] 条子星弧线。
## [param phase] 到 1.0 时抵达终点；[param correction] 只在原生回执已提供代伤点后校正尾端。
static func _split_path(origin: Vector2, finish: Vector2, index: int, phase: float, correction: Vector2) -> Vector2:
	var outward: Vector2 = Vector2.from_angle(float(index) * PI * 0.5 - 0.81) # 四枚从双星周围先远离彼此。
	var loft: Vector2 = outward * (49.0 + 13.0 * float(index % 2)) + Vector2(0.0, -21.0) # 侧抛后自然收向实靶。
	var lead: float = phase * phase * (1.45 - 0.45 * phase) # 早期先分流，后段才加速贴近目标。
	return origin.lerp(finish, lead) + loft * sin(phase * PI) + correction * smoothstep(0.79, 1.0, phase)

## 向 [param art] 加入 [param center] 处双星亮点与四道分流。
## [param approach] 延续主星飞行方向；[param ends] 和 [param identities] 记录实际选靶与空分支。
## [param recipients] 为真实血池受损点；[param age]、[param contact]、[param seed_value] 分别用于帧时序、接触时刻和光屑位置。
static func _twins(art: Ink, center: Vector2, approach: Vector2, ends: PackedVector2Array, identities: PackedInt64Array,
		recipients: Dictionary[int, Vector2], age: float, contact: float, seed_value: int) -> void:
	if age < 0.0 or age >= 0.52:
		return
	var pulse: float = 1.0 - smoothstep(0.035, 0.13, age) # 双星先一起照亮原生落点，再把光交给孩子。
	var phase: float = clampf((age - 0.017) / maxf(0.01, contact - 0.017), 0.0, 1.0) # 分流到达时间服从原生分裂。
	var contact_age: float = maxf(0.0, age - contact) # 碰撞前只取原锁定目标轨迹。
	var afterlight: float = 1.0 - smoothstep(0.0, 0.12, contact_age) # 飞尾短暂留在接触弧线后方。
	var join: Vector2 = center - approach * 22.0 * (1.0 - smoothstep(0.0, 0.082, age)) # 接上坠落末端，再向同一落格收拢。
	var separation: Vector2 = _twin_offset(approach) # 每对同根子星都从同一颗主星亮点发出。
	art.light(center, Vector2(57.0, 39.0), Color(Ink.IRIS, pulse * 0.83))
	art.star(center, Vector2(29.0, 17.0), approach, Ink.MOON, pulse * 0.91, 0.42)
	_twin_pair(art, join, approach, 0.73 + pulse * 0.27, pulse)
	_sparks(art, center, age, seed_value, 0.60, TWIN_COLD, TWIN_WARM)
	for index: int in ends.size(): # 四颗子星轻重或有不同，逻辑依然为现有四个分支。
		var finish: Vector2 = ends[index] # 目标移动时沿用该分支的最新碰撞框中心。
		var actual: Vector2 = recipients.get(index, finish) # 缺少承伤回执的分支不绘制触点。
		var correction: Vector2 = actual - finish # 护卫代伤时只校正最后一小段。
		var origin: Vector2 = center - approach * 17.0 + separation * (1.0 if index % 2 == 0 else -1.0) # 同一主星一冷一近色或一暖一近色。
		var tone: Color = TWIN_TONES[index] # 同源的两条尾色也能单独分辨。
		var hot: Color = Ink.MOON if index % 2 == 0 else TWIN_IVORY # 共享各自主星的芯色。
		var open: float = smoothstep(0.0, 0.18, phase) # 先从母星升亮，再清晰分开。
		var empty_fade: float = 1.0 - smoothstep(0.76, 0.98, phase) if identities[index] == 0 else 1.0 # 空枝的尾和星体在碰撞前一并熄灭。
		var trail_alpha: float = open * afterlight * empty_fade # 尾部只在原来的分裂窗内留下余光。
		var tail: float = maxf(0.0, phase - 0.71 + contact_age * 2.3) # 接触后逐渐收回最后的弯曲光丝。
		var tip: Vector2 = _split_path(origin, finish, index, phase, correction) # 第四条弧线和前三条独立运动。
		var direction: Vector2 = (tip - _split_path(origin, finish, index, maxf(0.0, phase - 0.065),
			correction)).normalized() # 和经过代伤校正后的末端朝向一致。
		if trail_alpha > 0.012:
			var prior: Vector2 = _split_path(origin, finish, index, tail, correction) # 余尾返回同一条已校正曲线。
			for sample: int in range(1, 8): # 每枝七段即可读出独立的弧线。
				var fraction: float = float(sample) / 7.0 # 尾尖小，前缘大。
				var before: float = float(sample - 1) / 7.0 # 前一截面的强度位置。
				var point: Vector2 = _split_path(origin, finish, index, lerpf(tail, phase, fraction), correction) # 取当下的世界轨迹点。
				art.stroke(prior, point, 1.0 + 33.0 * before, 1.0 + 33.0 * fraction,
					Color(Ink.ABYSS, trail_alpha * before * 0.51), Color(tone, trail_alpha * fraction * 0.91))
				art.stroke(prior, point, 0.8 + 5.6 * before, 0.8 + 5.6 * fraction,
					Color(tone, trail_alpha * before * 0.74), Color(hot, trail_alpha * fraction * 0.96))
				prior = point
		var live: float = open * empty_fade * float(age < contact) # 星体只存在于本分支的有效飞行时间。
		var head: Vector2 = tip - direction * 8.0 * phase # 星芒的前缘指向接触点。
		art.light(head, Vector2(27.0, 22.0), Color(Ink.ABYSS, live * 0.75), direction.angle())
		art.light(head, Vector2(24.0, 17.0), Color(tone, live * 0.87), direction.angle())
		art.star(head, Vector2(17.5, 12.7), direction.rotated(0.27), tone, live, 0.30, hot)
		if age >= contact and recipients.has(index):
			_contact(art, actual, direction, tone, hot, contact_age)

## 向 [param art] 加入 [param at] 处真实损血后的单次亮点。
## [param direction] 保留子星末端朝向，[param tone]、[param hot] 延续本星配色，[param age] 为接触后的秒数。
static func _contact(art: Ink, at: Vector2, direction: Vector2, tone: Color, hot: Color, age: float) -> void:
	var pulse: float = 1.0 - smoothstep(0.012, 0.145, age) # 承伤点一闪即落。
	if pulse <= 0.012:
		return
	art.light(at, Vector2(35.0, 27.0), Color(Ink.ABYSS, pulse * 0.66), direction.angle())
	art.light(at, Vector2(29.0, 23.0), Color(tone, pulse * 0.86), direction.angle())
	art.star(at, Vector2(21.0 + age * 23.0, 15.2), direction.rotated(0.44), tone, pulse, 0.52, hot)
	for index: int in 3: # 真实碰撞只留下三条很短的放射光丝。
		var ray: Vector2 = direction.rotated((float(index) - 1.0) * 0.57) # 余光延续入射方向。
		var drift: float = (1.0 - exp(-age * 20.0)) * (13.0 + float(index) * 4.0) # 从血池受伤点立刻散开。
		var sparkle: Vector2 = at + ray * drift # 末端不需要厚片或硬面。
		art.stroke(sparkle - ray * 8.0, sparkle, 0.6, 3.1, Color(tone, 0.0), Color(hot, pulse * 0.84))
