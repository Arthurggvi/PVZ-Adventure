## TMC-507 的逆行怀表。复归、擦除和脱离无敌分别读取真实事务与免疫来源。
extends Node2D

## 同一套铜件刻面也用于柯洛的契约回执。
const Ornate = preload("res://scripts/adventure/skills/clockmaker_art_ornaments.gd")
## 只沿用已有的自然结束音。
const Cue = preload("res://scripts/adventure/skills/character_skill_world_cue.gd")
## 炉口深色分开阴影和发亮铜缘。
const INK := Color("24162e")
## 齿面阴影压向红铜，避免在暖色地面上消失。
const COPPER := Color("9b483f")
## 经打磨的发条外缘。
const BRASS := Color("f6b656")
## 复归和表针最亮的窄面。
const IVORY := Color("fff3c4")
## 被移除的历史分支以偏冷的紫色消散。
const GHOST := Color("c197ed")
## 主怀表的可见战斗秒数。
const SHOW_END: float = 1.96
## 实际免疫撤销后的碎屑余光秒数。
const RELEASE_END: float = 1.44
## 全场仅保留数条引导光路，所有实际目标仍绘制其本地效果。
const MAX_THREADS: int = 10
## 斜卯和轴承形成真实的交错传动，其坐标归一到主表盘。
const GEAR_SOCKETS := [
	Vector3(-211, -25, 56), Vector3(-168, 64, 50), Vector3(-197, 129, 34),
	Vector3(170, 79, 62), Vector3(222, 3, 45), Vector3(177, -62, 39),
]
## 怀表四个主时位，用于镂刻罗马数字。
const ROMAN := ["XII", "III", "VI", "IX"]

## 原棋盘身份。普通暂停冻结演出，结算立刻移除。
var _source: RepeaterShotContext
## 本次批次的唯一免疫来源。
var _guard: Node
## 真实被本来源保护的实例 ID，画面不会转移给后来种下的植物。
var _guard_ids: PackedInt64Array
## 查验沿用原生免疫来源的注册键。
var _guard_id: int
## 本次提交实际恢复或撤回的世界坐标。
var _restored: PackedVector2Array
## 已被本次回溯擦除的原位置。
var _erased: PackedVector2Array
## 免疫中的实际位置；自然释放后停留在最后一次检测到的位置。
var _locks: PackedVector2Array = []
## 表轴的世界坐标。
var _center: Vector2
## 在不同宽高棋盘上保持表盘与格距大致成比例。
var _fit: float
## 演出的局部战斗秒。
var _age: float = 0.0
## 免疫来源自然撤销后的战斗秒，负值代表尚未结束。
var _release_age: float = -1.0

## [param source] 与 [param guard] 属于本次回溯事务。
## [param restored] 和 [param erased] 为已真实恢复与移除的世界坐标。
func _init(source: RepeaterShotContext, guard: Node, restored: PackedVector2Array, erased: PackedVector2Array) -> void:
	_source = source
	_guard = guard
	_guard_id = guard.get_instance_id()
	_guard_ids = guard.get("_ids")
	_restored = restored
	_erased = erased
	var bounds: Rect2 = BoardQueries.bounds(source.board.cells()) # 真实棋盘决定机械投影大小。
	_fit = clampf(minf(bounds.size.x / 745.0, bounds.size.y / 440.0), 0.60, 1.40)
	_center = bounds.get_center() - Vector2(0, 13.0) * _fit
	process_mode = Node.PROCESS_MODE_PAUSABLE

## 在世界空间绘制，位于棋盘及普通植物动作之上。
func _ready() -> void:
	TreePauseManager.pause_factors_changed.connect(_retire_if_inactive)
	global_transform = Transform2D.IDENTITY
	z_as_relative = false
	z_index = 376
	_scan_locks()

## 普通暂停保留当前画面。原局失效时返回 true 并同步隐藏。
func _retire_if_inactive() -> bool:
	if _source.is_active():
		return false
	hide()
	queue_free()
	return true

## [param delta] 推进机械时钟。免疫的结束只读取真实来源。
func _process(delta: float) -> void:
	if _retire_if_inactive():
		return
	_age += delta
	if _release_age >= 0.0:
		_release_age += delta
	elif not is_instance_valid(_guard) or _guard.is_queued_for_deletion():
		_release_age = 0.0
		Cue.play(self, "koro_rewind_end", -5.0)
	else:
		_scan_locks()
	if _age >= SHOW_END and _release_age >= RELEASE_END:
		queue_free()
		return
	queue_redraw()

## 查找本批来源仍注册在其生命组件上的活株，层叠同坐标只绘制一个外罩。
func _scan_locks() -> void:
	_locks.clear()
	for plant_id: int in _guard_ids: # 只查本次原生事务记录的身份。
		var plant: Plant000Base = instance_from_id(plant_id) as Plant000Base # 弱身份不会延长真实植株生命。
		if not is_instance_valid(plant) or not plant.is_inside_tree() or plant.is_death or plant.is_queued_for_deletion():
			continue
		if is_instance_valid(plant.hp_component) and plant.hp_component._immunity_sources.has(_guard_id) \
				and not _locks.has(plant.global_position):
			_locks.append(plant.global_position)

## 绘制本次怀表展机，以及正负两类事务和眼下的实际无敌。
func _draw() -> void:
	var reveal: float = smoothstep(0.10, 0.67, _age) # 齿轮先错位出现，再合拢成完整表盘。
	var snap: float = smoothstep(0.70, 1.41, _age) # 下半段的连续逆拨能跨过 Cut-in 收束。
	var alpha: float = reveal * (1.0 - smoothstep(1.46, SHOW_END, _age)) # 留一拍稳态供辨认表盘。
	if alpha > 0.01:
		_draw_winding_machine(reveal, snap, alpha)
		for index: int in range(mini(MAX_THREADS, _restored.size())): # 路径数量有界，并在全部复归位置中均匀取样。
			var picked: int = floori(float(index * _restored.size()) / float(mini(MAX_THREADS, _restored.size()))) # 在大批次中不集中显示一角。
			_draw_reverse_thread(_restored[picked], index, alpha)
		for point: Vector2 in _restored: # 每个真实恢复位置都留有銮金回光。
			_draw_restore(point, snap, alpha)
		for point: Vector2 in _erased: # 实际被移除的位置留下内塌的碎釉时环。
			_draw_erase(point, snap, alpha)
	if _release_age < 0.0:
		for point: Vector2 in _locks: # 只在本次真实无敌仍存在时画闭合外罩。
			_draw_lock(point)
	elif _release_age < RELEASE_END:
		for point: Vector2 in _locks: # 释放后的碎片留在最后受保护的真实位置。
			_draw_release(point)

## 以 [param reveal] 展开表壳与传动轮，再用 [param snap] 倒拨双针；[param alpha] 是短时舞台透明度。
func _draw_winding_machine(reveal: float, snap: float, alpha: float) -> void:
	var part: float = reveal * (1.0 - smoothstep(1.45, SHOW_END, _age)) # 壳体在最后余光中重新拉开。
	var sweep_angle: float = -PI * 0.38 - snap * TAU * 1.18 - _age * 0.18 # 秒针逆转，盖过缓慢倒转的分针。
	draw_set_transform(_center, -0.11, Vector2(_fit * (0.84 + 0.16 * reveal), _fit * 0.53))
	Ornate.glow(self, Vector2.ZERO, Vector2(775, 687), Color(COPPER, alpha * 0.31))
	for plane: int in 3: # 三道错开的机芯铜轨标明整场空间。
		var radius: float = 228.0 + float(plane) * 49.0 # 大钩臂在盘外以椭圆掠过棋盘。
		var angle: float = -2.72 - snap * 0.73 + float(plane) * 1.28 # 轨道各自错开开口。
		Ornate.brass_band(self, radius - 6.0, radius, angle, angle + 3.60,
			Color(INK, alpha * 0.55), Color(BRASS, alpha * (0.59 - float(plane) * 0.11)))
		draw_arc(Vector2.ZERO, radius - 2.0, angle + 0.18, angle + 2.96, 36, Color(IVORY, alpha * 0.51), 1.8, true)
	draw_set_transform(Vector2.ZERO)
	for index: int in GEAR_SOCKETS.size(): # 交错的齿轮按奇偶分配反向转速。
		var socket: Vector3 = GEAR_SOCKETS[index] # xy 为机芯坐标，z 为当前齿轮半径。
		var radial := Vector2(socket.x, socket.y) # 展开时沿表盘径向移出。
		var geared: float = (snap * 4.4 + _age * 0.21) * (1.0 if index % 2 == 0 else -1.15) # 相邻轮互啮并逆向转动。
		var offset: Vector2 = radial * (1.0 + (1.0 - part) * 0.23) # 机件出场和收场都保有位移。
		draw_set_transform(_center + offset * _fit, geared + index * 0.23, Vector2.ONE * _fit)
		_draw_gear(socket.z, 12 + (index % 3) * 3, alpha * 0.80)
	draw_set_transform(_center, -0.035, Vector2.ONE * _fit)
	Ornate.glow(self, Vector2.ZERO, Vector2(462, 452), Color(BRASS, alpha * 0.23))
	draw_circle(Vector2.ZERO, 164.0, Color(INK, alpha * 0.33), true, -1.0, true)
	draw_arc(Vector2.ZERO, 168.0, 0.0, TAU, 80, Color(INK, alpha * 0.88), 13.0, true)
	for quarter: int in 4: # 表壳四瓣存在短小的分割槽和机座螺丝。
		var origin: float = float(quarter) * TAU * 0.25 - PI * 0.5 # 从十二点开始顺时针走机械接缝。
		Ornate.brass_band(self, 157.0, 176.0, origin + 0.023, origin + PI * 0.5 - 0.023, Color(COPPER, alpha * 0.83), Color(BRASS, alpha))
		draw_arc(Vector2.ZERO, 172.0, origin + 0.09, origin + PI * 0.5 - 0.12, 30, Color(IVORY, alpha * 0.92), 2.7, true)
		draw_arc(Vector2.ZERO, 155.0, origin + 0.07, origin + PI * 0.5 - 0.05, 30, Color(BRASS, alpha * 0.69), 1.2, true)
		var engraving: Vector2 = Vector2.from_angle(origin) * 111.0 # 罗马字居中压在四个主时位以内。
		var number: String = ROMAN[quarter] # 怀表表面的机械标尺。
		var baseline: Vector2 = engraving + Vector2(-25, 7) # 居中宽度用于字母长短不同的四组读数。
		draw_string_outline(ThemeDB.fallback_font, baseline, number, HORIZONTAL_ALIGNMENT_CENTER, 50, 20, 5, Color(INK, alpha * 0.93))
		draw_string(ThemeDB.fallback_font, baseline, number, HORIZONTAL_ALIGNMENT_CENTER, 50, 20, Color(IVORY, alpha))
	for tick: int in 48: # 长短相间的内圈光栅避开了齿轮的外缘。
		var ray: Vector2 = Vector2.from_angle(float(tick) * TAU / 48.0) # 表面刻线径向排列。
		var length: float = 16.0 if tick % 4 == 0 else 7.0 # 十二条主刻线延伸到读数区。
		draw_line(ray * (148.0 - length), ray * 148.0, Color(BRASS, alpha * (0.95 if tick % 4 == 0 else 0.57)), 1.65, true)
	Ornate.brass_band(self, 137.0, 153.0, sweep_angle, sweep_angle + 2.45, Color(COPPER, alpha * 0.14), Color(IVORY, alpha * 0.77))
	_draw_hand(sweep_angle * 0.43 + 1.28, 104.0, 11.0, BRASS, alpha)
	_draw_hand(sweep_angle, 151.0, 6.0, IVORY, alpha)
	draw_circle(Vector2.ZERO, 18.0, Color(INK, alpha), true, -1.0, true)
	draw_circle(Vector2.ZERO, 13.0, Color(COPPER, alpha), true, -1.0, true)
	draw_circle(Vector2.ZERO, 9.0, Color(BRASS, alpha), false, 2.1, true)
	Ornate.glint(self, Vector2.ZERO, sweep_angle, Vector2(25, 6), Color(IVORY, alpha))
	for index: int in 34: # 固定数量的粗细火星逆吸入表壳。
		var salt: float = float(index) # 固定相位保证相邻画面不随机闪烁。
		var angle: float = salt * 2.39996 - _age * (0.52 + fmod(salt, 4.0) * 0.18) # 不同半径的锻光以各自速度回卷。
		var inward: float = fposmod(salt * 0.137 - _age * 0.41, 1.0) # 粒子复位时已经在透明段。
		var radius: float = lerpf(108.0, 350.0, inward) # 火星从盘外往靠近表盘的环口钻入。
		var at: Vector2 = Vector2.from_angle(angle) * Vector2(radius, radius * 0.75) # 压扁远处飞星的高度以保留战场。
		var twinkle: float = sin(inward * PI) * alpha # 只在轨道中段照亮。
		Ornate.glint(self, at, angle + 1.57, Vector2(5 + fmod(salt, 5.0), 1.7), Color(IVORY, twinkle * 0.83))
	draw_set_transform(Vector2.ZERO)

## 绘制局部 [param radius] 的 [param teeth] 齿铜轮，[param alpha] 同时控制暗轮芯与金箔。
func _draw_gear(radius: float, teeth: int, alpha: float) -> void:
	var perimeter := PackedVector2Array() # 一笔勾出整圈齿顶和齿根。
	for tooth: int in teeth: # 每只齿由两侧斜面和左右底座构成。
		var angle: float = float(tooth) * TAU / float(teeth) # 齿的中轴角度。
		var pitch: float = TAU / float(teeth) # 单齿在圆周上的宽度。
		perimeter.append(Vector2.from_angle(angle - pitch * 0.46) * (radius - 8.0))
		perimeter.append(Vector2.from_angle(angle - pitch * 0.25) * radius)
		perimeter.append(Vector2.from_angle(angle + pitch * 0.25) * radius)
		perimeter.append(Vector2.from_angle(angle + pitch * 0.46) * (radius - 8.0))
	draw_colored_polygon(perimeter, Color(INK, alpha * 0.60))
	perimeter.append(perimeter[0])
	draw_polyline(perimeter, Color(COPPER, alpha), 4.8, true)
	draw_polyline(perimeter, Color(BRASS, alpha), 1.8, true)
	draw_arc(Vector2.ZERO, radius - 12.0, 0.0, TAU, 32, Color(BRASS, alpha * 0.71), 1.7, true)
	for index: int in 5: # 镂空轮芯留下五条实心斜辐。
		var ray: Vector2 = Vector2.from_angle(float(index) * TAU / 5.0) # 轮辐随齿轮一同旋转。
		draw_line(ray * 6, ray * (radius - 15.0) + ray.orthogonal() * 6.0, Color(COPPER, alpha), 5.5, true)
		draw_line(ray * 8, ray * (radius - 15.0) + ray.orthogonal() * 6.0, Color(IVORY, alpha * 0.57), 1.7, true)
	draw_circle(Vector2.ZERO, radius * 0.21, Color(BRASS, alpha), false, 3.1, true)
	draw_circle(Vector2.ZERO, radius * 0.088, Color(IVORY, alpha), true, -1.0, true)

## [param angle] 控制表针方向，[param length] 与 [param width] 构成不同的针尖，
## [param tint] 和 [param alpha] 共同控制釉面。
func _draw_hand(angle: float, length: float, width: float, tint: Color, alpha: float) -> void:
	var ray: Vector2 = Vector2.from_angle(angle) # 针身沿长轴延伸。
	var side: Vector2 = ray.orthogonal() # 联结针芯与两瓣针翼。
	var body := PackedVector2Array([-ray * 37, side * width, ray * length, -side * width]) # 带配重的长矛型机针。
	draw_polygon(body, PackedColorArray([Color(COPPER, alpha), Color(BRASS, alpha), Color(tint, alpha), Color(INK, alpha)]))
	body.append(body[0])
	draw_polyline(body, Color(INK, alpha * 0.88), 2.3, true)
	draw_line(Vector2.ZERO, ray * length, Color(tint, alpha), 1.9, true)

## [param point] 为真实复归点，[param index] 提供路径错峰，[param alpha] 是当前舞台强度。
func _draw_reverse_thread(point: Vector2, index: int, alpha: float) -> void:
	var local: float = _age - float(index % 5) * 0.047 # 同时回溯的格子在画面中留出轻微先后。
	var flight: float = smoothstep(0.58, 1.41, local) # 幕布揭开时滑行的头部抵达真实目标。
	var brightness: float = alpha * sin(flight * PI) # 光路两端在静止时不画贯穿战场的直线。
	if brightness <= 0.025:
		return
	var tangent: Vector2 = (_center - point).orthogonal() * (0.28 if index % 2 == 0 else -0.28) # 光路弯向不同侧，避免完全压在一条线上。
	var guide: Vector2 = _center.lerp(point, 0.37) + tangent + Vector2(0, -60) * _fit # 真实终点之间仅保留装饰路径。
	var path := PackedVector2Array() # 当前拍只画运动头部后方的一小段缎光。
	var tail: float = maxf(0.0, flight - 0.31) # 头部从轴心开始，避免尾线采样重复。
	for index_on_tail: int in 13: # 二次插值的有限采样。
		var travel: float = lerpf(tail, flight, float(index_on_tail) / 12.0) # 头部前进时尾部同时缩短。
		path.append(_center.lerp(guide, travel).lerp(guide.lerp(point, travel), travel))
	draw_polyline(path, Color(INK, brightness * 0.91), 7.0 * _fit, true)
	draw_polyline(path, Color(BRASS, brightness), 3.4 * _fit, true)
	var head: Vector2 = path[path.size() - 1] # 刻面拖尾的头部位于当前路径末端。
	Ornate.glow(self, head, Vector2(51, 44) * _fit, Color(BRASS, brightness * 0.64))
	Ornate.glint(self, head, (point - guide).angle(), Vector2(19, 3.4) * _fit, Color(IVORY, brightness))

## [param point] 的复归余光随 [param snap] 展开，[param alpha] 控制离场。
func _draw_restore(point: Vector2, snap: float, alpha: float) -> void:
	var shape: float = 0.72 + 0.28 * snap # 两边推杆最终向活株合拢。
	var fire: float = alpha * (0.55 + sin(snap * PI) * 0.45) # 短促白光与余下的暗轮廓分开。
	draw_set_transform(point + Vector2(0, 8) * _fit, 0.0, Vector2(_fit, _fit * 0.43) * shape)
	Ornate.glow(self, Vector2.ZERO, Vector2(94, 99), Color(BRASS, fire * 0.52))
	Ornate.brass_band(self, 28.0, 43.0, 0.2, 2.94, Color(INK, fire * 0.65), Color(BRASS, fire))
	draw_arc(Vector2.ZERO, 43.0, -2.96, 2.93, 31, Color(IVORY, fire), 2.5, true)
	draw_set_transform(point + Vector2(0, -16) * _fit, 0.0, Vector2.ONE * _fit)
	for side: float in [-1.0, 1.0]: # 两条铜爪沿目标轮廓升起并向内扣合。
		var arm := PackedVector2Array([Vector2(side * 35, 23), Vector2(side * 42, -5), Vector2(side * 31, -33), Vector2(side * 20, -38)]) # 推杆远离植株正脸。
		draw_polyline(arm, Color(INK, fire * 0.77), 5.4, true)
		draw_polyline(arm, Color(BRASS, fire), 2.3, true)
		Ornate.glint(self, arm[3], -PI * 0.5, Vector2(11, 2.8), Color(IVORY, fire))
	draw_set_transform(Vector2.ZERO)

## [param point] 已被真实移除；[param snap] 收紧破碎支路，[param alpha] 余光不重建植物轮廓。
func _draw_erase(point: Vector2, snap: float, alpha: float) -> void:
	draw_set_transform(point + Vector2(0, -17.0) * _fit, 0.0, Vector2.ONE * _fit)
	var radius: float = lerpf(46.0, 22.0, snap) # 失效的表轨收缩为一个暗色轴点。
	Ornate.glow(self, Vector2.ZERO, Vector2(117, 100), Color(INK, alpha * 0.76))
	for index: int in 8: # 不生成历史实体，只抽离短刻线和紫色冷釉。
		var angle: float = float(index) * TAU / 8.0 + snap * 2.4 # 断轨从顺时针的另一个时间分支撤回。
		var ray: Vector2 = Vector2.from_angle(angle) # 薄片沿收缩轨道法线偏离。
		Ornate.brass_band(self, radius - 6.0, radius + 0.4, angle, angle + 0.45, Color(INK, alpha), Color(GHOST, alpha * 0.85))
		Ornate.glint(self, ray * (radius + 9.0), angle - 0.75, Vector2(13.0 - snap * 6.0, 3.3), Color(GHOST, alpha * 0.76))
	draw_line(Vector2(-9, -12), Vector2(7, 10), Color(GHOST, alpha * 0.73), 2.1, true)
	draw_set_transform(Vector2.ZERO)

## 仅在 [param point] 的无敌来源仍有效时闭合铜壳，边缘轮廓保留角色剪影。
func _draw_lock(point: Vector2) -> void:
	var light: float = 0.73 + 0.19 * sin(_age * 6.8 + point.x * 0.026) # 无敌期间锁扣维持浅幅呼吸。
	draw_set_transform(point + Vector2(0, -19) * _fit, 0.0, Vector2(_fit, _fit * 1.16))
	Ornate.glow(self, Vector2(0, -32), Vector2(77, 30), Color(BRASS, light * 0.46))
	draw_arc(Vector2.ZERO, 33.0, -2.91, -0.23, 22, Color(INK, light), 5.6, true)
	draw_arc(Vector2.ZERO, 33.0, -2.91, -0.23, 22, Color(IVORY, light), 2.5, true)
	draw_arc(Vector2.ZERO, 35.5, 0.34, 2.80, 17, Color(BRASS, light), 3.1, true)
	Ornate.glint(self, Vector2(0, -33), -PI * 0.5, Vector2(7, 6), Color(IVORY, light))
	draw_set_transform(Vector2.ZERO)

## 本批真正结束之后，[param point] 的铜壳以分离的刻片回落，连续环即时消失。
func _draw_release(point: Vector2) -> void:
	var life: float = clampf(_release_age / RELEASE_END, 0.0, 1.0) # 只是自然撤销后的残片，不能承接原免疫轮廓。
	var alpha: float = 1.0 - smoothstep(0.09, 1.0, life) # 铜色由高亮变成轻淡余烬。
	var reach: float = 1.0 - pow(1.0 - life, 2.7) # 回弹起始最快，收尾有细小的下落。
	draw_set_transform(point + Vector2(0, -20) * _fit, 0.0, Vector2.ONE * _fit)
	Ornate.glow(self, Vector2.ZERO, Vector2(105, 145), Color(BRASS, alpha * (1.0 - smoothstep(0.0, 0.48, life)) * 0.42))
	for index: int in 8: # 放射铜片数量固定，亮度按离开节奏交错。
		var angle: float = float(index) * TAU / 8.0 + reach * 0.69 # 锁片散开并逐一倒转。
		var ray: Vector2 = Vector2.from_angle(angle) # 残片飞离，但绝不描出完整护圈。
		var at: Vector2 = ray * Vector2(27.0 + 30.0 * reach, 33.0 + 44.0 * reach) + Vector2(0, life * life * 24.0) # 重力使余光晚些落回地面。
		Ornate.glint(self, at, angle + _release_age * 4.1, Vector2(9.0, 3.0) * (1.0 - life * 0.46), Color(BRASS.lerp(IVORY, float(index % 2) * 0.73), alpha))
	draw_set_transform(Vector2.ZERO)
