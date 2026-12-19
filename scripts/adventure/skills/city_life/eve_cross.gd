## 南十字星的冰雪路口。路锥沿真实拐弯流星轨迹降下，十字路标只取本次结算过的地格。
extends RefCounted

## 变道曲线由原版连续目标追踪维护。
const Flight := preload("res://scripts/adventure/skills/eve_cross_flight_art.gd")
## 交通队画材。
const Patrol := preload("res://scripts/adventure/skills/city_life/eve_patrol.gd")
## 路面与雪花光迹。
const Fx := preload("res://scripts/adventure/skills/city_life/field.gd")

## 在 [param c] 上按 [param clock] 绘制 [param shots]。所有标线附着到 [param board] 仍存在的实格。
static func draw_road(c: Node2D, shots: Array, clock: float, board: BoardRuntime) -> void:
	for shot: Variant in shots: # 先铺路面，叠加时不盖住新的落星。
		if shot.done and not shot.impact_cells.is_empty():
			var age: float = clock - shot.impact # 真实触地后的秒数。
			if age < 0.71:
				_crosswalk(c, board, shot.impact_address, shot.impact_cells, age)

## 在 [param c] 上绘制 [param shots] 中的空中道具和信号灯，播放位置由 [param clock] 指定。
static func draw(c: Node2D, shots: Array, clock: float) -> void:
	for i: int in shots.size(): # 各组交替落下引导信号与路锥。
		var shot: Variant = shots[i] # 保留已锁定落点和实际飞行。
		if clock < shot.launch:
			continue
		var signal_car := i % 4 == 0 # 一组四人共用一盏红灯。
		if not shot.done:
			var u: float = (clock - shot.launch) / (shot.impact - shot.launch) # 从本发发射到接触的比例。
			_drop(c, shot.cross_flight, shot.aim, u, signal_car)
		elif not shot.impact_cells.is_empty():
			_halt(c, shot.landing, clock - shot.impact, signal_car)

## [param c] 上在 [param board] 内投影 [param cells]。按相对 [param address] 的距离错开反光高峰，使用触地后 [param age] 秒。
static func _crosswalk(c: Node2D, board: BoardRuntime, address: Vector2i, cells: Array[PlantCell], age: float) -> void:
	for cell: PlantCell in cells: # 稀疏棋盘或移动平台撤走的格子不补画。
		if not CharacterSkillTargetQuery.is_live_grid_cell(board, cell):
			continue
		var offset := cell.row_col - address # 确定支臂方向。
		var depth := absi(offset.x) + absi(offset.y) # 十字中心为零。
		var local := age - 0.029 * depth # 亮纹依次传开。
		var a := Fx.gate(local, -0.036, 0.048, 0.16, 0.63) # 余光严格短于一组落星的清理窗口。
		if a < 0.005:
			continue
		var rect := cell.get_global_rect() # 实际落在当前实格的中心和两端。
		var center := rect.get_center() # 与原技能中心判定同位。
		if depth == 0:
			Fx.glow(c, center, rect.size * 2.11, Color(Patrol.SNOW, a * 0.94))
			Patrol.aim(c, center, rect.size.x * 0.44, -0.31 + age * 2.5, Patrol.BLUE, a)
			Fx.stamp(c, Patrol.SHEET, 4, center, rect.size.x * 0.76, age * 1.7, Color(Color.WHITE, a), Vector2(1.0, 0.70))
			continue
		var along := Vector2(offset.y, offset.x).normalized() # 逻辑行沿竖轴。
		var span := absf(along.dot(rect.size)) # 本路投影。
		var width := minf(rect.size.x, rect.size.y) * 0.44 # 只覆盖地格中间的一条路。
		var light := Patrol.AMBER if offset.x == 0 else Patrol.BLUE # 纵向冷光、横向黄光。
		Fx.glow(c, center, rect.size * 1.38, Color(light, a * 0.38))
		c.draw_set_transform(center, along.angle())
		var base := Color(Patrol.COAT, a * 0.67) # 交点下方连接四个支臂，到外端逐渐变为亮蓝。
		var far := Color(Patrol.BLUE, a * 0.21) if depth == 2 else base # 路面末端融入草皮。
		var near := -span * (0.80 if depth == 1 else 0.5) # 第一格靠近路口，半格内不延伸至对面。
		var brim := width * 0.5 # 横向半宽。
		c.draw_primitive(PackedVector2Array([Vector2(near, -brim), Vector2(span * 0.5, -brim),
			Vector2(span * 0.5, brim), Vector2(near, brim)]), PackedColorArray([base, far, far, base]), PackedVector2Array())
		if depth == 1:
			var arrow := PackedVector2Array([Vector2(near, -brim * 0.52), Vector2(near + span * 0.16, 0), Vector2(near, brim * 0.52)]) # 路口反光箭头。
			c.draw_polyline(arrow, Color(light, a), 3.0, true)
		for side: int in [-1, 1]: # 亮边是原斩击十字的连续导线。
			var y := width * 0.47 * side # 距中线的横向偏移。
			c.draw_line(Vector2(near, y), Vector2(span * 0.5, y), Color(light, a * 0.92), 2.5, true)
		for k: int in 4: # 按格长切分为四道反光条。
			var x := (k - 1.5) * span * 0.244 # 斑马纹横跨支臂。
			var hot := 1.0 - smoothstep(0.02, 0.19, absf(local - k * 0.042)) # 流动的车灯扫过标线。
			c.draw_rect(Rect2(x - span * 0.066, -width * 0.34, span * 0.132, width * 0.68), Color(Patrol.SNOW, a * (0.47 + hot * 0.48)))
		c.draw_set_transform(Vector2.ZERO)

## 沿 [param flight] 在 [param u] 处转向，在 [param c] 上提示 [param landing]。[param lamp] 对应一组里的引导星。
static func _drop(c: Node2D, flight: Flight, landing: Vector2, u: float, lamp: bool) -> void:
	var a := smoothstep(0.0, 0.13, u) # 尾迹从画面上沿进入。
	var tint := Patrol.RED if lamp else Patrol.AMBER # 头星有红芯。
	Patrol.aim(c, landing, lerpf(54, 30, u), -1.71 * u, tint, a * 0.92)
	var path := PackedVector2Array() # 仅复用原始变道记录，避免落点改变时拖尾整体瞬移。
	for i: int in 11: # 取真实曲线的近端。
		path.append(flight._point_at(u - 0.32 + 0.032 * i))
	var tip := path[-1] # 迫近交点的车灯。
	var axis := flight._direction_at(u) # 控制速度带和路锥倾斜。
	Fx.ribbon(c, path, 41, Color(Patrol.BLUE, 0), Color(tint, a * 0.92))
	Fx.ribbon(c, path, 7.5, Color(tint, 0), Color(Patrol.SNOW, a))
	Fx.ribbon(c, path, 2.4, Color(Patrol.SNOW, 0), Color(Patrol.AMBER, a), -7.0)
	Fx.glow(c, tip, Vector2.ONE * 119, Color(tint, 0.76 * a))
	if lamp:
		Fx.stamp(c, Patrol.SHEET, 4, tip, 83.0, u * 4.8, Color(Color.WHITE, a))
	else:
		Fx.stamp(c, Patrol.SHEET, 3, tip - axis * 16, 74.0, clampf(axis.angle() - PI * 0.5, -0.68, 0.68) * (1.0 - smoothstep(0.76, 1.0, u)), Color(Color.WHITE, a))
	Fx.glint(c, tip + axis * 9, 21, Color(Patrol.SNOW, a), axis.angle())

## [param c] 上的 [param landing] 已实际命中。[param age] 驱动回弹和冰晶散开，首发 [param lamp] 亮红灯。
static func _halt(c: Node2D, landing: Vector2, age: float, lamp: bool) -> void:
	var a := Fx.gate(age, -0.02, 0.04, 0.33, 0.75) # 收紧余光比实际施放节点略早。
	if a < 0.003:
		return
	var u := smoothstep(0.0, 0.39, age) # 雪从中心炸开。
	var rebound := sin(PI * u) # 在零点和落定时不移动。
	var stretch := Vector2(1.0 + 0.34 * u, 0.79 - 0.42 * u) # 退成一圈薄霜。
	Fx.stamp(c, Patrol.SHEET, 5, landing + Vector2(0, 16), 126 + 31 * rebound, 0.0, Color(Color.WHITE, (1.0 - u) * a), stretch, Vector2(254, 399))
	if lamp:
		Patrol.signal_lamp(c, landing - Vector2(0, 41 + 13 * rebound), 111.0, 0, a)
	else:
		var sink := 1.0 - smoothstep(0.03, 0.52, age) # 锥桶迅速缩回，保留真正承伤的敌人可见。
		Fx.stamp(c, Patrol.SHEET, 3, landing + Vector2(0, 9 - 16 * rebound), 69.0 * (1.0 - 0.14 * u), 0.14 * rebound, Color(Color.WHITE, a * sink), Vector2(1.0 + 0.11 * rebound, 1.0), Vector2(267, 412))
	Fx.glint(c, landing, 47 * (1.0 - u), Color(Patrol.SNOW, a), 0.05 + 0.23 * u)
