## 时间契约的三个蜡印与卡槽反馈。亮印表示仍可借用，暗印与收缩细线对应偿还。
extends Control

## 与逆行怀表共用柯洛的金工。
const Ornate = preload("res://scripts/adventure/skills/clockmaker_art_ornaments.gd")
## 沿用真实扣除一次名额已有的提示音。
const Cue = preload("res://scripts/adventure/skills/character_skill_world_cue.gd")
## 原契约固定有三个名额；只用于表现层的实体蜡印。
const SEAL_COUNT: int = 3
## 单次盖章从票面飞抵到散尽的表现秒数。
const STAMP_TIME: float = 0.87
## 确认所有已用卡都结清以后，票据合缝的表现秒数。
const CLOSE_TIME: float = 0.61
## 卡槽下方三个蜡印的外框尺寸，以视口逻辑像素计。
const RECEIPT := Vector2(114, 34)
## 褪色紫檀框及暗蜡阴影。
const INK := Color("251831")
## 暖色受光的黄铜与边缘压花。
const GOLD := Color("f6bb65")
## 点亮的蜡和刻痕高光。
const IVORY := Color("fff1c4")
## 外框上沿受光面。
const PAPER := Color("f9e4ac")
## 外框下沿深色铜面。
const PAPER_SHADE := Color("c58c54")
## 原卡冷却期间的暗红铜印。
const WAX := Color("79454e")

## 一次真实借款的飞行印记。只在当前票面存留短暂的图形反馈。
class Stamp:
	## 真实盖印的卡牌实例 ID。
	var card_id: int
	## 被消耗的实体蜡印在票据上的序号，从零开始。
	var slot: int
	## 动画开始的战斗秒。
	var born: float

## 提供原生卡槽，不添加按钮或改动卡片。
var _game: MainGameManager
## 原契约是可借资格的唯一判定来源。
var _contract: Node
## 本轮次与阶段的身份。
var _source: RepeaterShotContext
## 当前真实的剩余透支次数。
var _left: int = 0
## 短时间重叠的盖章回执，最多等于三次名额。
var _stamps: Array[Stamp] = []
## 真实借款后仍在冷却的卡及其原生起始计时；零表示等待该帧完成种植结算。
var _repayments: Dictionary[int, float] = {}
## 随战斗暂停的票据时间。
var _age: float = 0.0
## 最后一个实际账目结清的战斗秒。负值表示当前合同还有效。
var _closed_at: float = -1.0

## [param game] 提供真实卡栏，[param contract] 提供本轮逐卡判定。
func _init(game: MainGameManager, contract: Node) -> void:
	_game = game
	_contract = contract
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mouse_filter = MOUSE_FILTER_IGNORE
	z_index = 7
	set_process(false)

## 结算可在场景树冻结前改变阶段，普通暂停应冻结原画面。
func _ready() -> void:
	TreePauseManager.pause_factors_changed.connect(_clear_if_inactive)

## 从 [param source] 刷新 [param remaining] 个名额。[param fresh] 表示清空上一轮票据并展开新票。
func update_contract(source: RepeaterShotContext, remaining: int, fresh: bool = false) -> void:
	_source = source
	if _clear_if_inactive():
		return
	_left = remaining
	if fresh:
		_age = 0.0
		_closed_at = -1.0
		_stamps.clear()
		_repayments.clear()
	show()
	set_process(true)
	queue_redraw()

## [param card] 成功放置并实际用去一个名额后，票面蜡印才飞抵这张卡。
func stamped(card: Card) -> void:
	var seal := Stamp.new() # 扣额和 UI 刷新均在同一原生结算帧。
	seal.card_id = card.get_instance_id()
	seal.slot = clampi(SEAL_COUNT - _left, 0, SEAL_COUNT - 1)
	seal.born = _age
	_stamps.append(seal)
	_repayments[seal.card_id] = 0.0
	set_process(true)
	Cue.play(self, "koro_contract_paid", -4.0)

## [param delta] 只推进回执动画与读取冷却。真正偿还完毕后，不再给同卡后续冷却着色。
func _process(delta: float) -> void:
	if _clear_if_inactive():
		return
	_age += delta
	for id: int in _repayments.keys(): # 读回至多三张已用卡的实际冷却。
		var card: Card = instance_from_id(id) as Card # 不持有卡，换卡时账目自动从此图层撤下。
		if not is_instance_valid(card) or card.is_queued_for_deletion() or not card._is_cooling:
			_repayments.erase(id)
		elif _repayments[id] <= 0.0:
			_repayments[id] = maxf(0.001, card._cool_timer)
	while not _stamps.is_empty() and _age >= _stamps[0].born + STAMP_TIME:
		_stamps.pop_front()
	if _left == 0 and _repayments.is_empty() and _stamps.is_empty() and _closed_at < 0.0:
		_closed_at = _age
	if _closed_at >= 0.0 and _age - _closed_at >= CLOSE_TIME:
		hide()
		set_process(false)
		return
	queue_redraw()

## 离开原战局立即清空并隐藏，返回 true；普通暂停保留显示。
func _clear_if_inactive() -> bool:
	if _source != null and _source.is_active():
		return false
	_left = 0
	_repayments.clear()
	_stamps.clear()
	hide()
	set_process(false)
	return true

## 一次读取当前布局，票据、轨迹、卡角均绘制在同一 UI 坐标系。
func _draw() -> void:
	if not is_instance_valid(_contract) or not is_instance_valid(_game.card_slot_root):
		return
	var from_canvas: Transform2D = get_global_transform_with_canvas().affine_inverse() # 从卡栏画布变换到回执画布。
	var card_bounds := Rect2() # 收集当前可见卡面范围以停靠票据。
	var card_rects: Dictionary[int, Rect2] = {} # 当前盖章只追踪存在而且可见的实卡。
	for card: Card in _game.card_slot_root.curr_cards: # 放缩后的卡栏使用自己的实际布局。
		if not is_instance_valid(card) or not card.is_visible_in_tree():
			continue
		var rect: Rect2 = from_canvas * (card.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, card.size)) # 对齐真实卡片外缘。
		var id: int = card.get_instance_id() # 区分出战栏里的每张实例。
		card_bounds = card_bounds.merge(rect) if card_bounds.has_area() else rect
		card_rects[id] = rect
		if _contract.can_borrow(card):
			_draw_eligible(rect)
		elif _repayments.has(id) and card._is_cooling:
			var balance: float = clampf(card._cool_timer / maxf(_repayments[id], 0.001), 0.0, 1.0) # 只显示原卡真实剩余时间比例。
			_draw_repaying(rect, balance)
	if not card_bounds.has_area():
		return
	var viewport_rect: Rect2 = from_canvas * get_viewport_rect() # 窄屏也保留票据的右侧切角。
	# 紧贴卡槽下沿而不遮盖费用与原生按钮。
	var anchor := Vector2(clampf(card_bounds.position.x, viewport_rect.position.x + 5.0, maxf(viewport_rect.position.x + 5.0,
		viewport_rect.end.x - RECEIPT.x - 5.0)), card_bounds.end.y + 9.0)
	_draw_receipt(anchor)
	for stamp: Stamp in _stamps: # 同帧的多张卡各自保留已兑现的回执。
		if card_rects.has(stamp.card_id):
			_draw_stamp(stamp, anchor, card_rects[stamp.card_id])

## 在真正可借的 [param rect] 外部展出两条铜臂和上沿行光，保持植物与价格可读。
func _draw_eligible(rect: Rect2) -> void:
	var flicker: float = 0.73 + 0.19 * cos(_age * 4.5 - rect.position.x * 0.032) # 每张卡的电镀高光沿卡栏错开。
	for side: float in [-1.0, 1.0]: # 左右支臂勾到卡边外，不抢占原按钮。
		var edge := Vector2(rect.get_center().x + side * (rect.size.x * 0.5 + 1.0), rect.position.y + 3.0) # 卡角尺寸随真实卡面位置移动。
		# 曲臂上端压着一小片倒角。
		var crook := PackedVector2Array([edge + Vector2(-side * 11.0, 0), edge + Vector2(-side * 4.0, 0),
			edge + Vector2(0, 4), edge + Vector2(0, 17), edge + Vector2(-side * 3.0, 21)])
		draw_polyline(crook, Color(INK, 0.96), 5.0, true)
		draw_polyline(crook, Color(GOLD, flicker), 2.5, true)
		Ornate.glint(self, edge + Vector2(0, 11), PI * 0.5, Vector2(5.0, 3.2), Color(IVORY, flicker))
	var inner: Rect2 = rect.grow(-4.0) # 走光横过顶部框线，避免照亮卡面中心。
	var carriage: float = fposmod(_age * 0.61 + rect.position.x * 0.003, 1.0) # 同一条金线的高光循环。
	var top := Vector2(lerpf(inner.position.x, inner.end.x, carriage), rect.position.y + 3.0) # 沿同一块实卡的顶部滑行。
	Ornate.glow(self, top, Vector2(32, 15), Color(GOLD, 0.67 * sin(carriage * PI)))
	draw_line(Vector2(inner.position.x, top.y), Vector2(inner.end.x, top.y), Color(IVORY, flicker * 0.79), 1.4, true)

## 真实已借且仍在冷却的 [param rect] 贴暗蜡，下面细线按原卡 [param balance] 收缩。
func _draw_repaying(rect: Rect2, balance: float) -> void:
	var mark := Vector2(rect.end.x - 7.0, rect.position.y + 10.0) # 顶角避开底部植物价格。
	_wax_seal(mark, 8.8, 0.0, Color(WAX, 0.98), 0.95)
	var bar := Rect2(Vector2(rect.position.x + 2.0, rect.end.y - 3.0), Vector2(maxf(1.0, rect.size.x - 4.0), 4.0)) # 细回执线贴原卡下沿。
	draw_rect(bar, Color(INK, 0.90))
	draw_rect(Rect2(bar.position + Vector2(1, 1), Vector2(maxf(0.0, bar.size.x - 2.0) * balance, 2.0)), Color("d28b7a"))

## 在卡槽下方的 [param anchor] 展开蜡印。可借名额逐枚亮起，消耗后仅保留暗刻。
func _draw_receipt(anchor: Vector2) -> void:
	var open: float = smoothstep(0.44, 1.13, _age) # 原切入收尾时顶开铜盒。
	var closed: float = smoothstep(0.10, CLOSE_TIME, _age - _closed_at) if _closed_at >= 0.0 else 0.0 # 实际结清才折起。
	var opacity: float = open * (1.0 - closed) # 全透明时不提交图形。
	if opacity <= 0.01:
		return
	draw_set_transform(anchor + Vector2(0, -2.0 * (1.0 - open)), 0.0,
		Vector2(1.0, lerpf(0.35, 1.0, open) * (1.0 - closed * 0.55)))
	var frame := Rect2(Vector2.ZERO, RECEIPT) # 小盒占地约两张卡宽。
	Ornate.glow(self, frame.get_center(), frame.size + Vector2(13.0, 16.0), Color(INK, opacity * 0.58))
	Ornate.plaque(self, frame, 10.0, Color(INK, opacity), Color(WAX.darkened(0.53), opacity), Color(PAPER_SHADE, opacity))
	draw_line(Vector2(13.0, 2.0), Vector2(RECEIPT.x - 13.0, 2.0), Color(PAPER, opacity * 0.77), 1.2, true)
	for slot: int in SEAL_COUNT: # 三个实际余额，仅使用连续的亮度和实物位置。
		var on: bool = slot >= SEAL_COUNT - _left # 最先熄灭的亮印正是当前飞出的那一枚。
		var point: Vector2 = _seal_point(slot) # 与飞入卡面时的起点一致。
		var shine: float = opacity * (0.85 + 0.13 * sin(_age * 3.8 - float(slot) * 0.72)) # 热铜反光，暗印保持静态。
		if on:
			Ornate.glow(self, point, Vector2(32.0, 29.0), Color(GOLD, shine * 0.61))
		_wax_seal(point, 10.7, 0.0, Color(GOLD if on else WAX.darkened(0.48), opacity), shine if on else opacity * 0.43)
	draw_set_transform(Vector2.ZERO)

## 返回第 [param slot] 枚蜡印的局部位置，与飞行回执共用实体起点。
func _seal_point(slot: int) -> Vector2:
	return Vector2(23.0 + float(slot) * 34.0, RECEIPT.y * 0.5)

## [param stamp] 从真实票面 [param anchor] 起步，在已成交的卡片 [param rect] 上压出带火星的金印。
func _draw_stamp(stamp: Stamp, anchor: Vector2, rect: Rect2) -> void:
	var t: float = _age - stamp.born # 当前这笔独立扣额的可见年龄。
	var begin: Vector2 = anchor + _seal_point(stamp.slot) # 确切的票面蜡印位置。
	var end: Vector2 = rect.get_center() + Vector2(0, 3.0) # 压章发生在实卡本身。
	var bridge: Vector2 = begin.lerp(end, 0.52) + Vector2(0, -54.0 - absf(begin.x - end.x) * 0.14) # 弯曲的蜡屑划过卡栏，而不横挡操作带。
	var flight: float = smoothstep(0.0, 0.32, t) # 前半段蜡印挪向实卡，后半段立即压合。
	var head: Vector2 = begin.lerp(bridge, flight).lerp(bridge.lerp(end, flight), flight) # 二次贝塞尔曲线的当前位置。
	if flight < 1.0:
		var trail := PackedVector2Array() # 有界的飞行金光拖尾。
		for step: int in 13: # 尾部只取当前头部后的有限路径。
			var part: float = flight * (0.33 + 0.67 * float(step) / 12.0) # 起点不会出现一整条静止连线。
			trail.append(begin.lerp(bridge, part).lerp(bridge.lerp(end, part), part))
		draw_polyline(trail, Color(INK, 0.94), 6.0, true)
		draw_polyline(trail, Color(GOLD, 0.95), 3.0, true)
		Ornate.glow(self, head, Vector2(59, 49), Color(GOLD, 0.61))
		_wax_seal(head, lerpf(12.5, 18.0, flight), -t * 12.0, GOLD, 0.95)
		return
	var impact: float = smoothstep(0.32, STAMP_TIME, t) # 压章的刻线越过卡边后沿外缘退淡。
	var alpha: float = 1.0 - impact # 金光只保留于真正种下该卡的成功事件。
	Ornate.glow(self, end, Vector2(91, 77) * (1.0 + impact * 0.28), Color(GOLD, alpha * 0.79))
	_wax_seal(end, lerpf(26.0, 9.0, impact), -0.24 + impact * 0.14, Color(WAX, alpha * 0.72), alpha)
	var frame: Rect2 = rect.grow(impact * 17.0) # 光沿外缘走，不改卡牌操作和碰撞边界。
	Ornate.plaque(self, frame, 7.0, Color(IVORY, 0.0), Color(GOLD, 0.0), Color(GOLD, alpha * 0.92))
	for spark: int in 10: # 铜屑走开后，仍在冷却的实卡只留下暗蜡。
		var angle: float = float(spark) * TAU / 10.0 # 十枚火星沿不同刻面方向射出。
		var point: Vector2 = end + Vector2.from_angle(angle) * (23.0 + impact * (22.0 + float(spark % 3) * 8.0)) # 不扩展成其他卡的印记。
		Ornate.glint(self, point, angle, Vector2(5.5, 1.85), Color(IVORY, alpha))

## 在 [param center] 处绘制旋转 [param turn] 的实心蜡印。
## [param radius] 为印面半径，[param tint] 为蜡底色，[param alpha] 控制沙漏刻线。
func _wax_seal(center: Vector2, radius: float, turn: float, tint: Color, alpha: float) -> void:
	var edge := PackedVector2Array() # 八角旧铜模由交错的蜡瓣组成。
	for lobe: int in 16: # 窄圆面保留略微起伏的印泥轮廓。
		var angle: float = turn + float(lobe) * TAU / 16.0 # 角度沿当前飞行动画。
		var ray: Vector2 = Vector2.from_angle(angle) # 外圈蜡瓣的刻面方向。
		edge.append(center + ray * radius * (1.0 if lobe % 2 == 0 else 0.89))
	draw_colored_polygon(edge, tint)
	edge.append(edge[0])
	draw_polyline(edge, Color(INK, alpha), 2.8, true)
	draw_polyline(edge, Color(GOLD, alpha * 0.94), 1.25, true)
	draw_arc(center, radius * 0.67, turn + 0.10, turn + 6.06, 25, Color(IVORY, alpha * 0.83), 1.2, true)
	var shaft: Vector2 = Vector2.from_angle(turn + PI * 0.5) * radius * 0.38 # 沙漏的主轴随蜡印转动。
	var cross: Vector2 = shaft.orthogonal() * 0.83 # 刻线两端封住细细的沙漏。
	draw_line(center - shaft - cross, center - shaft + cross, Color(IVORY, alpha), 1.2, true)
	draw_line(center + shaft - cross, center + shaft + cross, Color(IVORY, alpha), 1.2, true)
	draw_line(center - shaft - cross, center + shaft + cross, Color(IVORY, alpha), 1.1, true)
	draw_line(center - shaft + cross, center + shaft - cross, Color(IVORY, alpha), 1.1, true)
