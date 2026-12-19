## 恒星供能、场上阳光拖尾与余额扣款光流；预览使用单独的示意轨迹。
extends RefCounted

## 银蓝外焰与白热内芯，保留金色阳光的色相迁移。
const BLUE: Color = Color(0.21, 0.65, 1.0)
## 近白电离光芯。
const WHITE: Color = Color(0.88, 0.97, 1.0)
## 原始视觉阳光的金色。
const GOLD: Color = Color(1.0, 0.72, 0.16)
## 掌星供能共用23个纵截面，保留22段原始扰动采样。
const FEED_ROWS: int = 23
## 横向九点分别承载透明外缘、冷蓝气鞘和移动热芯。
const FEED_COLUMNS: int = 9
## 本招30份确定性视觉阳光的出发位置和时间。
var _suns: Array[Dictionary] = []
## 世界尺寸比例，仅作用于特效几何。
var _unit: float = 1.0
## 固定207个共享顶点，每帧只更新位置，不叠画独立光带。
var _feed_points := PackedVector2Array()
## 与共享顶点一一对应的冷蓝发射与横向柔边透明度。
var _feed_colors := PackedColorArray()
## 固定352个三角形的连接表，仅在本绘制器创建时分配。
var _feed_indices := PackedInt32Array()

## 预建连续供能网格的固定拓扑；没有纹理、材质或视口资源。
func _init() -> void:
	_feed_points.resize(FEED_ROWS * FEED_COLUMNS)
	_feed_colors.resize(FEED_ROWS * FEED_COLUMNS)
	_feed_indices.resize((FEED_ROWS - 1) * (FEED_COLUMNS - 1) * 6)
	var cursor: int = 0 # 当前单元的六个索引写入位置。
	for row: int in range(FEED_ROWS - 1): # 相邻纵截面共享整排顶点。
		for column: int in range(FEED_COLUMNS - 1): # 相邻横截面共边，不重复覆盖接缝。
			var first: int = row * FEED_COLUMNS + column # 当前单元朝掌心一侧的首顶点。
			_feed_indices[cursor] = first
			_feed_indices[cursor + 1] = first + FEED_COLUMNS
			_feed_indices[cursor + 2] = first + 1
			_feed_indices[cursor + 3] = first + 1
			_feed_indices[cursor + 4] = first + FEED_COLUMNS
			_feed_indices[cursor + 5] = first + FEED_COLUMNS + 1
			cursor += 6

## [param ctx] 提供真实桥面行和视域；[param unit] 为290高度对应的比例。
func configure(ctx: Dictionary, unit: float) -> void:
	stop()
	_unit = unit
	if bool(ctx.get("combat_enabled", false)):
		return # 正式战斗只绘制真实Sun轨迹，不创建任何演出替身。
	var rows: PackedFloat32Array = ctx.get("rows", PackedFloat32Array([220.0, 310.0, 400.0, 490.0])) # 四条实际桥面的脚点。
	var bounds: Rect2 = ctx.get("bounds", Rect2(-200.0, 0.0, 1500.0, 750.0)) # 场地可视范围。
	var star: Vector2 = ctx.get("star", Vector2(650.0, 240.0)) # 限制视觉阳光出现在前场。
	var rng: RandomNumberGenerator = RandomNumberGenerator.new() # 不污染游戏随机数序列。
	rng.seed = 273091
	for index: int in range(30): # 固定30份，完整20秒内依序吞入。
		var lane: int = index % maxi(1, rows.size()) # 每行都有视觉阳光经过。
		var ground: float = rows[lane] if not rows.is_empty() else bounds.get_center().y # 容错仅用于场外演出。
		var left: float = bounds.position.x + bounds.size.x * 0.16 # 避免HUD和左边缘。
		var right: float = maxf(left + 40.0, star.x - 95.0 * unit) # 不在手后生成阳光。
		var origin: Vector2 = Vector2(rng.randf_range(left, right), ground - rng.randf_range(18.0, 42.0) * unit) # 阳光初始中心。
		_suns.append({"origin": origin, "at": 2.1 + float(index) * 0.63, "flight": rng.randf_range(0.67, 1.06), "bend": rng.randf_range(-85.0, 85.0), "phase": rng.randf_range(0.0, TAU)})

## [param batch] 接收批量几何；[param t] 与 [param ctx] 均来自正式动作控制器。
func draw(batch: Object, t: float, ctx: Dictionary) -> void:
	var star: Vector2 = ctx.get("star", Vector2.ZERO) # 吸入终点每帧跟随真实锚点。
	if bool(ctx.get("combat_enabled", false)):
		if t >= 2.0 and t < 22.0: _real_suns(batch, ctx) # 真实吸流严格遵守完整20秒窗口。
	else:
		_preview_suns(batch, t, star)
	if t >= 1.0 and t < 22.0:
		_corona(batch, star, t, ctx)
	elif t >= 22.0 and t < 25.0:
		_burst(batch, star, t - 22.0)

## 将正额扣款的光粒提交到 [param batch]，从计数器 [param origin] 弯向 [param star]。
## [param age] 为本次扣款后的动作秒数，光粒入星后只留下短暂的冷光。
func draw_balance_drain(batch: Object, origin: Vector2, star: Vector2, age: float) -> void:
	var flash: float = 1.0 - smoothstep(0.04, 0.25, age) # 数字下沿迅速亮起，随后让位给飞行光粒。
	batch.glow(origin, Vector2(34.0, 18.0) * _unit, GOLD, flash * 0.72)
	var travel: float = clampf(age / 0.56, 0.0, 1.0) # 半秒多的飞行给每秒一次的扣款留出间隔。
	if travel < 1.0:
		var bend: float = 62.0 # 曲线向下绕开卡槽，再折向星心。
		var head: Vector2 = _curve(origin, star, travel * travel, bend) # 临近星心时加速，与场上阳光的吸入节奏一致。
		var tint: Color = GOLD.lerp(WHITE, smoothstep(0.55, 0.98, travel)) # 入星前由金色过渡为银白。
		var fade: float = 1.0 - smoothstep(0.88, 1.0, travel) # 光粒与旧尾迹一起收束。
		var radius: float = lerpf(6.0, 2.6, travel) * _unit # 近星核时缩小光粒轮廓。
		_tail(batch, origin, star, travel, bend, fade)
		batch.glow(head, Vector2.ONE * radius * 3.1, tint, fade * 0.87)
		_sun(batch, head, radius, travel * 2.1, Color(tint, fade))
	var arrival: float = smoothstep(0.47, 0.56, age) * (1.0 - smoothstep(0.56, 0.73, age)) # 短促的入星响应。
	batch.glow(star, Vector2(43.0, 31.0) * _unit, BLUE, arrival * 0.78)

## [param batch] 只在预览中绘制确定性太阳；[param t] 为原秒数，[param star] 为吸入终点。
func _preview_suns(batch: Object, t: float, star: Vector2) -> void:
	for sun: Dictionary in _suns: # 仅当前可见阳光提交几何。
		var at: float = float(sun["at"]) # 本份阳光开始移动的秒数。
		var flight: float = float(sun["flight"]) # 本份飞行时间。
		var age: float = t - at # 负值保持在桥面上方。
		if age > flight or t >= 22.0 or t < maxf(0.0, at - 4.2):
			continue
		var origin: Vector2 = sun["origin"] # 从固定世界起点离开，不随手移动原点。
		var u: float = clampf(age / flight, 0.0, 1.0) # 阳光沿曲线的归一时间。
		var weight: float = smoothstep(maxf(0.0, at - 4.2), maxf(0.3, at - 3.7), t) # 场内生成淡入。
		var center: Vector2 = _curve(origin, star, u * u, float(sun["bend"])) # 末段明显加速。
		if age < 0.0:
			center.y += sin(t * 2.1 + float(sun["phase"])) * 2.0 * _unit
		if u > 0.02:
			_tail(batch, origin, star, u, float(sun["bend"]), weight)
		var tint: Color = GOLD.lerp(WHITE, smoothstep(0.42, 0.98, u)) # 阳光临近恒星被蓝白离子化。
		var radius: float = lerpf(8.0, 3.2, u) * _unit # 吞入前收缩，非整块图像变小。
		batch.glow(center, Vector2.ONE * radius * 2.5, tint, weight * 0.52)
		_sun(batch, center, radius, t * 0.5 + float(sun["phase"]), Color(tint, weight))

## [param batch] 接收尾光；[param ctx] 中sun_paths来自真实Sun运动，12个trail点为旧到新；绝不补画太阳本体。
func _real_suns(batch: Object, ctx: Dictionary) -> void:
	for record: Dictionary in ctx.get("sun_paths", []): # 没有真实在途Sun时自然零绘制。
		var trail: PackedVector2Array = record.get("trail", PackedVector2Array()) # 与真实Sun同帧的世界点。
		var progress: float = clampf(float(record.get("progress", 0.0)), 0.0, 1.0) # 接近星核才从金色电离为银蓝。
		for index: int in range(1, trail.size()): # 最多12点，最后一点即真实Sun的world_position。
			var part: float = float(index) / float(trail.size() - 1) # 尾端淡、光头浓。
			var ion: float = smoothstep(0.80, 1.0, progress) * part # 保留大部分金色吸流。
			batch.ribbon(trail[index - 1], trail[index], part * 4.0 * _unit, part * 5.0 * _unit, Color(GOLD.lerp(BLUE, ion), part * 0.20))
			batch.ribbon(trail[index - 1], trail[index], part * 0.75 * _unit, part * 1.1 * _unit, Color(GOLD.lerp(WHITE, ion), part * 0.86))

## 返回从 [param start] 经 [param bend] 弯折到 [param finish] 的三次曲线中 [param u] 对应的世界位置。
func _curve(start: Vector2, finish: Vector2, u: float, bend: float) -> Vector2:
	var control_a: Vector2 = start.lerp(finish, 0.27) + Vector2(0.0, bend * _unit) # 先提起再向核心会聚。
	var control_b: Vector2 = finish + Vector2(-65.0, -bend * 0.22) * _unit # 近星体切向拉伸。
	return start.bezier_interpolate(control_a, control_b, finish, u)

## [param batch] 绘制 [param start] 至 [param finish] 的 [param u] 前段；[param bend] 为弯曲量，[param gain] 为强度。
func _tail(batch: Object, start: Vector2, finish: Vector2, u: float, bend: float, gain: float) -> void:
	var old: Vector2 = _curve(start, finish, pow(maxf(0.0, u - 0.22), 2.0), bend) # 连续拖尾起点。
	for step: int in range(1, 13): # 有界12段，不为每段建立节点。
		var phase: float = float(step) / 12.0 # 从尾端到光头的比例。
		var q: float = lerpf(maxf(0.0, u - 0.22), u, phase) # 同一曲线上的采样时刻。
		var point: Vector2 = _curve(start, finish, q * q, bend) # 本段末端。
		var tint: Color = GOLD.lerp(BLUE, smoothstep(0.75, 0.99, q)) # 大部分路径保持原版金流，近核才被电离。
		batch.ribbon(old, point, phase * 4.8 * _unit, phase * 5.6 * _unit, Color(tint, gain * phase * 0.13))
		batch.ribbon(old, point, phase * 0.8 * _unit, phase * 1.1 * _unit, Color(GOLD.lerp(WHITE, smoothstep(0.75, 0.99, q)), gain * phase * 0.82))
		old = point

## [param batch] 绘制中心 [param center]、半径 [param radius]、旋转 [param angle] 和光色 [param tint] 定义的12芒太阳。
func _sun(batch: Object, center: Vector2, radius: float, angle: float, tint: Color) -> void:
	var points: PackedVector2Array = PackedVector2Array() # 交替内外缘构成实际太阳轮廓。
	var colors: PackedColorArray = PackedColorArray() # 从近白芯到金色尖端渐变。
	var indices: PackedInt32Array = PackedInt32Array() # 中心扇形允许非凸星形。
	points.append(center)
	colors.append(Color(WHITE, tint.a))
	for index: int in range(24): # 十二道光芒的内外顶点。
		var reach: float = radius * (1.0 if index % 2 == 0 else 0.54) # 真实轮廓半径。
		points.append(center + Vector2.from_angle(angle + float(index) * TAU / 24.0) * reach)
		colors.append(tint)
		indices.append_array(PackedInt32Array([0, index + 1, (index + 1) % 24 + 1]))
	batch.triangles(points, indices, colors)

## [param batch] 围绕 [param star] 绘制火舌；[param t] 为原秒数，[param ctx] 提供真实手锚和同相压力，末1.2秒收紧。
func _corona(batch: Object, star: Vector2, t: float, ctx: Dictionary) -> void:
	var gain: float = smoothstep(1.0, 2.5, t) # 起手光焰逐步形成。
	var charge: float = clampf((t - 2.0) / 20.0, 0.0, 1.0) # 完整吞噬强度。
	var compress: float = 1.0 - 0.93 * smoothstep(20.8, 21.94, t) # 原V3末段坍缩为针核，光粒和星心冷雾同时内收。
	var hand: Vector2 = ctx.get("left_hand", star) # 与身体当前掌心完全同源的世界锚点。
	var strain: float = clampf(float(ctx.get("strain", 0.75 + 0.13 * sin(t * 2.3) + 0.08 * sin(t * 5.1))), 0.0, 1.0) # 使用身体同一呼吸压力，不另起节拍。
	_feed(batch, hand, star, t, strain, gain)
	for index: int in range(12): # 主焰体由解析场连续绘制，此处只补嵌入火云的细热粒，不画放射三角叶片。
		var phase: float = fposmod(float(index) * 0.618034 - t * 0.31, 1.0) # 热粒在不同深度缓慢向内卷入。
		var angle: float = float(index) * 2.399963 + t * 0.42 + phase * 1.4 # 不等距排列，避免规则轮辐。
		var offset: Vector2 = Vector2.from_angle(angle) * (26.0 + phase * 35.0 + charge * 10.0) # 默认热粒嵌在卷曲冠层。
		if index % 3 == 0: offset = Vector2(sin(t * 3.2 + angle) * 4.0, (32.0 + phase * 105.0) * (-1.0 if index % 2 == 0 else 1.0)) # 同一12粒预算内补纵芒细粒，不增几何批次。
		var point: Vector2 = star + offset * compress * _unit # 全部热粒随相同针核压缩。
		batch.glow(point, Vector2(3.8, 2.1) * _unit, WHITE, gain * sin(PI * phase) * 0.22)
	batch.glow(hand, Vector2(54.0, 43.0) * _unit, BLUE, gain * 0.68)
	batch.glow(star, Vector2(62.0, 44.0) * compress * _unit, BLUE, gain * (0.13 + charge * 0.16))

## [param batch] 合并 [param hand] 至 [param star] 的单张连续体积流，横向柔边避免接缝白齿。
## [param t] 决定流速和爆前收紧，[param strain] 与身体同相，[param gain] 为现有星体起手包络。
func _feed(batch: Object, hand: Vector2, star: Vector2, t: float, strain: float, gain: float) -> void:
	var delta: Vector2 = star - hand # 锚点随手势更新，绝不使用预览画面固定像素。
	var distance: float = delta.length() # 过近时跳过，防止零向量或宽带覆盖整个手掌。
	if t < 1.45 or t >= 22.0 or distance < 4.0 * _unit:
		return
	var axis: Vector2 = delta / distance # 供能从掌心流向星体的单位方向。
	var normal: Vector2 = Vector2(-axis.y, axis.x) # 所有截面共用掌星法线，纵向投影单调且没有叠段。
	var squeeze: float = 1.0 - 0.88 * smoothstep(20.8, 21.94, t) # 原V3压至细流，22秒才整体切断。
	var power: float = gain * smoothstep(1.45, 2.0, t) * (0.86 + strain * 0.24) * (0.26 + squeeze * 0.74) # 针核前余流同步变薄，保持连续而不提前断流。
	var base_width: float = minf((12.0 + 7.0 * strain) * _unit, distance * 0.18) * squeeze # 宽厚但依据实际掌星间距限制截面。
	var packet: float = 0.2 + fposmod(t * 0.82, 1.0) * 0.6 # 短白热能量包在内部移动，不形成整条白电线。
	for row: int in range(FEED_ROWS): # 首尾截面与真实掌心、星体同源，共享相邻单元。
		var u: float = float(row) / float(FEED_ROWS - 1) # 当前截面沿真实两端锚点的位置。
		var folded: float = sin(u * 13.0 - t * 6.3) + 0.43 * sin(u * 31.0 + t * 8.1) # 两个连续频段形成非均匀翻卷。
		var center: Vector2 = hand.lerp(star, u) + normal * folded * 3.7 * _unit * sin(PI * u) * squeeze # 两端精确贴合，中段扰动。
		var width: float = base_width * (0.30 + 0.83 * sin(PI * u)) * (0.77 + 0.34 * pow(sin(u * 21.0 - t * 7.2), 2.0)) # 气团截面分段变宽和变窄。
		var feather: float = smoothstep(0.0, 0.17, u) # 掌边透明羽化，避免把电光盖成新手套。
		var heat: float = exp(-pow((u - packet) / 0.115, 2.0)) # 只有短内部片段达到白热，不沿全程等宽。
		var roll: float = 0.10 * sin(u * 13.0 - t * 5.3) + 0.045 * sin(u * 29.0 + t * 2.7) # 热芯在气鞘内偏心翻卷，不增加独立白色侧齿。
		for column: int in range(FEED_COLUMNS): # 九点横向插值形成连续蓝层和完全透明的外边。
			var across: float = float(column) / float(FEED_COLUMNS - 1) * 2.0 - 1.0 # 横截面从负侧外缘到正侧外缘。
			var edge: float = pow(maxf(0.0, 1.0 - across * across), 1.35) # 横向平滑衰减至完全透明的外缘。
			var cool: float = 0.075 + (0.24 + 0.12 * strain) * exp(-pow(across / 0.47, 2.0)) # 同一网格内保留宽气鞘和较浓蓝层。
			var hot: float = (0.10 + heat * 0.68) * exp(-pow((across - roll) / 0.16, 2.0)) # 白热仅占窄横截面及移动短包。
			var vertex: int = row * FEED_COLUMNS + column # 连续网格的共享顶点位置。
			_feed_points[vertex] = center + normal * (across * width * 2.2)
			_feed_colors[vertex] = Color(BLUE * cool + WHITE * hot, power * feather * edge)
	batch.triangles(_feed_points, _feed_indices, _feed_colors)

## [param batch] 绘制围绕 [param star] 的有限碎光；[param age] 从22秒起计，保留径向加速度与衰减。
func _burst(batch: Object, star: Vector2, age: float) -> void:
	var fade: float = exp(-age * 2.0) * (1.0 - smoothstep(2.2, 3.0, age)) # 自然余辉，不停帧抹去。
	for index: int in range(46): # 确定性辐射碎光，不分配精灵纹理。
		var angle: float = float(index) * 2.399963 + 0.11 * sin(float(index) * 4.3) # 黄金角分布避免规则轮辐。
		var speed: float = (160.0 + 250.0 * fposmod(float(index) * 0.38197, 1.0)) * _unit # 分层爆轰速度。
		var direction: Vector2 = Vector2.from_angle(angle) # 固定本次碎光的方向。
		var center: Vector2 = star + direction * (22.0 * _unit + speed * age) + Vector2(0.0, age * age * 23.0) # 微重力落弧。
		batch.ribbon(center - direction * (9.0 + age * 22.0) * _unit, center, 1.8 * _unit, 0.0, Color(WHITE, fade * 0.64))
		batch.glow(center, Vector2(5.0, 3.0) * _unit, BLUE, fade * 0.22)

## 丢弃当前动作的有限轨迹，不持有正式阳光引用。
func stop() -> void:
	_suns.clear()
