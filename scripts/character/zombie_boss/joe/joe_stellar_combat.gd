## 结算恒星捕食的真实掉落阳光与余额，并把扣款事件交给同一动作时钟上的表现。
extends RefCounted

## 主线熔炉数值表；非主线保持原生技能。
const MainlineBalance = preload("res://scripts/character/zombie_boss/shared/furnace_mainline_balance.gd")

## 吸收从2秒持续到22秒，随后沿用原生两秒灼烧。
const BIRTH: float = 2.0
## 完整20秒结束的爆发时刻，与JoeActionTiming一致。
const BURST: float = 22.0
## 每完整一秒最多夺取的实际余额，不允许出现负数。
const DRAIN: int = 25
const VoltageHit=preload("res://scripts/character/zombie_boss/joe/joe_voltage_hit.gd")
## 本场真实宿主；跨场或离场时适配器主动释放。
var _game: MainGameManager
## 角色世界锚点所用的画布，不拥有角色生命周期。
var _host: WeakRef
## 与身体/特效共用的上下文字典持有者。
var _context: RefCounted
## 状态来源身份，仅用于既有负面状态协议。
var _source_id: int = 0
## 当前是否还接纳新掉落阳光。
var _absorbing: bool = false
## 下一次余额扣除的动作秒数。
var _next_drain: float = BIRTH + 1.0
## 下一次收集Sun候选的动作秒数，避免每帧分配孩子列表。
var _next_scan: float = BIRTH
## 已由本次动作夺取、正在沿弯轨入星的原生Sun节点。
var _captured: Array[Dictionary] = []
## 只读验收数值，不替代真实战斗状态。
var metrics: Dictionary = {"claimed_suns": 0, "claimed_value": 0, "balance_stolen": 0, "drain_ticks": 0, "burn_applied": 0}

## [param game]和[param boss]必须同场；[param context]为表现控制器持有的唯一上下文。
func configure(game: MainGameManager, boss: ZB000Base, context: RefCounted) -> void:
	_game = game
	_host = weakref(boss)
	_context = context
	_source_id = boss.get_instance_id()

## 在原生stellar_birth事件开始；不会提前消耗第一秒余额。
func begin() -> void:
	stop()
	_absorbing = true
	_next_drain = BIRTH + 1.0
	_next_scan = BIRTH
	metrics = {"claimed_suns": 0, "claimed_value": 0, "balance_stolen": 0, "drain_ticks": 0, "burn_applied": 0}
	if _context != null and is_instance_valid(_game) and is_instance_valid(_game.card_manager):
		var slot: CardSlotBattle = _game.card_manager.card_slot_battle # 现有计数和阳光图标都在同一槽内。
		if is_instance_valid(slot):
			_context.get("data")["balance_slot"] = weakref(slot)

## [param t]只取表现控制器的动作秒数；暂停时没有独立时间推进。
func advance(t: float) -> void:
	if _absorbing:
		_drain_until(t)
		if t < BURST and t >= _next_scan:
			_next_scan = t + 0.1
			_capture_suns(t)
	for index: int in range(_captured.size() - 1, -1, -1): # 原Sun删除后不保留悬空对象。
		var record: Dictionary = _captured[index] # 仅此原生Sun的入星路径与原尺寸。
		var sun: Sun = record.ref.get_ref() as Sun # 不延长Sun节点寿命。
		if not is_instance_valid(sun) or sun.is_queued_for_deletion():
			_captured.remove_at(index)
			continue
		var u: float = clampf((t - float(record.born)) / float(record.duration), 0.0, 1.0) # 入星速度逐步加快。
		var target: Vector2 = _star_in_sun_canvas(sun) # 身体呼吸、镜头和不同CanvasLayer共同参与定位。
		var progress: float = u * u # 保留明显向核心加速的弯曲飞行。
		sun.global_position = Vector2(record.start).bezier_interpolate(Vector2(record.control), target, target, progress)
		sun.scale = Vector2(record.scale) * (1.0 - 0.88 * progress)
		_update_trail(record, sun, target, u)
		if u >= 1.0:
			sun.queue_free()
			_captured.remove_at(index)
	if _context != null: _context.get("data")["sun_paths"] = _captured

## [param record]原生Sun的同一曲线；[param sun]提供画布映射，[param target]是星心，[param u]为当前飞行相位。
func _update_trail(record: Dictionary, sun: Sun, target: Vector2, u: float) -> void:
	var host: Node2D = _host.get_ref() as Node2D if _host != null else null # 当前Boss世界画布。
	if not is_instance_valid(host): return
	var mapping: Transform2D = host.get_canvas_transform().affine_inverse() * sun.get_canvas_transform() # 原Sun画布转同一世界坐标。
	var trail: PackedVector2Array = record.get("trail", PackedVector2Array()) # 每份真实Sun十二点，按旧至新排列。
	trail.resize(12)
	for index: int in 12: # 最后一点精确等于本帧原Sun位置，不伪造另一个头部。
		var phase: float = maxf(0.0, u - float(11 - index) * 0.03) # 沿原加速曲线留下有限短尾。
		trail[index] = mapping * Vector2(record.start).bezier_interpolate(Vector2(record.control), target, target, phase * phase)
	record.trail = trail; record.progress = u; record.world_position = mapping * sun.global_position

## 原生爆发事件先结清第20次整秒扣除，再给当前全部存活植物施加同一种灼烧。
func burst() -> void:
	if not _absorbing:
		return
	_drain_until(BURST)
	_absorbing = false
	if not is_instance_valid(_game) or _game.board == null:
		return
	var seen: Dictionary[int, bool] = {} # 多格植物与伴生占位按真实实例去重。
	for cell: PlantCell in _game.board.cells(): # 权威棋盘中的本体、壳层和伴生均由living_plants提供。
		for plant: Plant000Base in cell.living_plants(): # 原生状态入口自行判定存活、免疫与合法出战身份。
			if not is_instance_valid(plant) or seen.has(plant.get_instance_id()):
				continue
			seen[plant.get_instance_id()] = true
			if AdventurePlantNegativeEffects.apply(plant, AdventurePlantNegativeEffects.Kind.BURN, _source_id, 2.0):
				metrics.burn_applied = int(metrics.burn_applied) + 1

## 逐次结清截至动作秒数 [param t] 的扣款，最迟结到爆发时刻。
## 掉帧补扣时把本帧实际扣掉的余额合为一次可读的动画。
func _drain_until(t: float) -> void:
	var drained: int = 0 # 本帧从余额中实际扣下的总额，包含不足一整笔的尾款。
	while _next_drain <= t and _next_drain <= BURST:
		_next_drain += 1.0
		metrics.drain_ticks = int(metrics.drain_ticks) + 1
		if not is_instance_valid(_game) or not is_instance_valid(_game.card_manager):
			continue
		var slot: CardSlotBattle = _game.card_manager.card_slot_battle # 真实余额setter同时刷新HUD和费用门槛。
		if not is_instance_valid(slot):
			continue
		var host: ZB000Base = _host.get_ref() as ZB000Base if _host != null else null # 仍在场的乔提供阶段权威。
		var phase_two: bool = is_instance_valid(host) and bool(host.get("phase_two_authority")) # 狂暴期使用独立扣款值。
		var requested: int = DRAIN + 25 if phase_two else DRAIN # 非主线每秒的原生扣款上限。
		if MainlineBalance.active(_game):
			requested = MainlineBalance.STELLAR_DRAIN_PHASE_TWO if phase_two else MainlineBalance.STELLAR_DRAIN
		var amount: int = VoltageHit.drain(_game, requested) # 可能低于定额，也可能已经无可扣余额。
		metrics.balance_stolen = int(metrics.balance_stolen) + amount
		drained += amount
		if phase_two:
			print("JOE_PHASE2_STELLAR_DRAIN requested=", requested, " actual=", amount)
	if drained > 0 and _context != null:
		_context.get("data")["balance_drain"] = {"amount": drained, "born": t}

## 接管动作秒数 [param t] 时仍能收走的场上原生阳光。
func _capture_suns(t: float) -> void:
	if not is_instance_valid(_game) or not is_instance_valid(_game.suns):
		return
	for child: Node in _game.suns.get_children(): # 只接纳同一战场真实掉落容器内的Sun。
		var sun: Sun = child as Sun # 金币和其他可收集物不受恒星影响。
		if sun == null or sun.collected or sun.is_queued_for_deletion():
			continue
		sun.collected = true
		if sun.spawn_sun_tween != null and sun.spawn_sun_tween.is_valid():
			sun.spawn_sun_tween.kill()
		var button: BaseButton = sun.get_node_or_null("Button") as BaseButton # 原点击入口同样被夺取状态锁住。
		if button != null:
			button.disabled = true
			button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var start: Vector2 = sun.global_position # 保留原Sun当下的真实位置，不创建替身。
		var target: Vector2 = _star_in_sun_canvas(sun) # 跨画布后得到相同视觉星心。
		var bend: Vector2 = Vector2(0.0, -clampf(start.distance_to(target) * 0.2, 24.0, 150.0)) # 曲线高点随真实距离变化。
		var duration: float = minf(clampf(start.distance_to(target) / 750.0, 0.38, 1.2), maxf(0.001, BURST - t)) # 最后入星者也在同一爆发前到达。
		_captured.append({"ref": weakref(sun), "start": start, "control": start.lerp(target, 0.45) + bend, "scale": sun.scale, "born": t, "duration": duration})
		metrics.claimed_suns = int(metrics.claimed_suns) + 1
		metrics.claimed_value = int(metrics.claimed_value) + sun.sun_value

## 把世界星心转换到[param sun]实际画布，不假设掉落层与Boss使用相同CanvasLayer。
func _star_in_sun_canvas(sun: Sun) -> Vector2:
	var host: Node2D = _host.get_ref() as Node2D if _host != null else null # 只借仍在本场的Boss画布。
	if not is_instance_valid(host) or _context == null:
		return sun.global_position
	var data: Dictionary = _context.get("data") # 与原画手锚、星体和吸光曲线同一共享字典。
	var star: Vector2 = data.get("star", host.global_position) # 从不根据人物身高再估算位置。
	return sun.get_canvas_transform().affine_inverse() * (host.get_canvas_transform() * star)

## 打断后回收已夺取的在途阳光和扣款动画；已经发出的原生灼烧由目标自身结束。
func stop() -> void:
	_absorbing = false
	for record: Dictionary in _captured: # 夺取已提交，不把同一份阳光再次发给玩家。
		var sun: Sun = record.ref.get_ref() as Sun # 目标可以先于Boss离场。
		if is_instance_valid(sun):
			sun.queue_free()
	_captured.clear()
	if _context != null and not _context.get("data").is_empty():
		_context.get("data")["sun_paths"] = []
		_context.get("data").erase("balance_drain")
		_context.get("data").erase("balance_slot")
