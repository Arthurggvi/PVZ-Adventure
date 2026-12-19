## 摆尾在浪头触地时结算前半场敌人，伤害与位移共享同一击的空间范围。
extends CharacterSkillEffect

## 大肥鱼共用的战场动画；接触帧由其时间轴驱动。
const Visual = preload("res://scripts/adventure/skills/deepseek_whale_field_visual.gd")
## 地面推移时长，单位为游戏秒。
const PUSH_SECONDS: float = 0.38
## 可被鲸尾扫中的受击层，潜地和已被拖入水底的单位保持原状态。
const HIT_STATES: int = Zombie000Base.E_BeAttackStatusZombie.IsNorm \
	| Zombie000Base.E_BeAttackStatusZombie.IsSky | Zombie000Base.E_BeAttackStatusZombie.IsJump \
	| Zombie000Base.E_BeAttackStatusZombie.IsDownPool | Zombie000Base.E_BeAttackStatusZombie.IsJumpInPool

## 返回 [param rank] 级按实际场地范围和原生伤害结算的说明。
func rank_description(rank: int) -> String:
	return "鲸尾拍击靠屋的半场，对范围内的敌方僵尸造成 %d 点基础伤害，并向刷怪侧击退 %s 格。开战时进入冷却。" % [
		_damage(rank), String.num(_cells(rank), 2).trim_suffix(".0")]

## 返回 [param rank] 级的基础伤害与击退格数。
func rank_metrics(rank: int) -> Dictionary[String, String]:
	return {"伤害": str(_damage(rank)), "击退": "%s格" % String.num(_cells(rank), 2).trim_suffix(".0")}

## [param context] 仍处于可施放阶段时允许查询本次命中范围。
func can_execute(context: CharacterSkillContext) -> bool:
	return context != null and context.is_active()

## 按 [param context] 的棋盘锁定拍击区域；空场不启动演出。
## [param resolve] 接收接触帧的操作，光效提前离场时释放起手。
func begin(context: CharacterSkillContext, resolve: Callable) -> bool:
	var bounds: Rect2 = BoardQueries.bounds(context.board.cells()) # 稀疏、移动及屋顶地图均使用世界几何。
	bounds.size.x *= 0.5
	if not bounds.has_area() or _targets(context, bounds).is_empty():
		return false
	var battle: RepeaterShotContext = context.state_source() # 传给演出及受击后的位移门禁。
	return Visual.play(battle, Visual.Motif.TAIL, bounds, PackedVector2Array(),
		_contact.bind(context, battle, bounds, resolve), resolve.bind(Callable()))

## 在 [param context] 的接触帧内读取锁定的 [param bounds]，普通敌人与开放受击框的僵王均可承伤。
static func _targets(context: CharacterSkillContext, bounds: Rect2) -> Array[Character000Base]:
	var targets: Array[Character000Base] = [] # 减少位移或伤害造成登记变更时的迭代风险。
	for target: Character000Base in context.hostile_targets(): # 复用场上登记及敌方身份过滤。
		var zombie := target as Zombie000Base # 普通僵尸额外检查潜地和空中等受击层。
		if zombie != null and (zombie.curr_be_attack_status & HIT_STATES) == 0:
			continue
		var x: float = _strike_point(target).x # 横向覆盖全部进攻行，屋顶斜坡不影响筛选。
		if x >= bounds.position.x and x <= bounds.end.x:
			targets.append(target)
	return targets

## 查找 [param target] 的世界接触点。普通僵尸用脚点，僵王用当前开放的受击框。
static func _strike_point(target: Character000Base) -> Vector2:
	return target.hurt_box_component.hurt_box_real.global_position if target is ZB000Base else target.global_position

## 触地时请 [param resolve] 兑现 [param context]、[param battle] 与 [param bounds] 的拍击。
## 只有实际伤害或推移位置产生定点水花。
static func _contact(context: CharacterSkillContext, battle: RepeaterShotContext,
		bounds: Rect2, resolve: Callable) -> PackedVector2Array:
	var anchors: Array[Vector2] = [] # 同步结算写入实际接触点，供本次演出读取。
	resolve.call(_impact.bind(context, battle, bounds, anchors))
	return PackedVector2Array(anchors)

## 在 [param context] 兑现 [param bounds] 的拍击。[param battle] 令推移随原阶段失效。
## 把有效接触写入 [param anchors]。死亡、抵抗位移及转伤继续走原生路径。
static func _impact(context: CharacterSkillContext, battle: RepeaterShotContext,
		bounds: Rect2, anchors: Array[Vector2]) -> bool:
	var damage: int = _damage(context.rank) # 该技能等级的基础伤害。
	var cells: float = _cells(context.rank) # 击退方向固定为刷怪侧。
	var scope := CombatHitScope.new() # 保护者和真实承伤者在同一击内去重。
	var receipt: Dictionary = {} # 复用，本次命中由受击端重置回执。
	var valid_push := func() -> bool: return battle.is_active() # 轨迹持有战局快照，直到整次位移结束。
	for target: Character000Base in _targets(context, bounds): # 伤害回调可能同步清除后续目标。
		if not CharacterSkillTargetQuery.is_valid_hostile(context, target):
			continue
		var point: Vector2 = _strike_point(target) # 先记录接触点，避免击杀后的对象继续参与表现。
		target.be_attacked_bullet(damage, BulletRegistry.AttackMode.Norm, true, false, 0, -1, receipt, scope)
		var pushed: bool = CharacterSkillTargetQuery.is_valid_hostile(context, target) and target is Zombie000Base \
			and _push(context.board, target as Zombie000Base, cells, valid_push) # 僵王保留位移免疫。
		if pushed or int(receipt.get("actual_loss", 0)) > 0:
			anchors.append(point)
	return not anchors.is_empty()

## 用 [param board] 的实地方格推移 [param zombie] [param cells] 格，[param valid_push] 核验原战局。
static func _push(board: BoardRuntime, zombie: Zombie000Base, cells: float, valid_push: Callable) -> bool:
	if not is_instance_valid(zombie.move_component) or not zombie.move_component.can_receive_forced_displacement():
		return false
	var cell: PlantCell = board.nearest_cell(zombie.global_position, zombie.lane) # 优先沿命中行的真实格距。
	if cell == null:
		cell = board.nearest_cell(zombie.global_position)
	var distance: float = board.local_pitch(cell).x * cells # 无可用格距时只结算伤害。
	return distance > 0.0 and zombie.move_component.apply_forced_displacement(Vector2(distance, 0.0),
		PUSH_SECONDS, 0.0, Callable(), MoveComponent.PushMode.SMOOTH_REPLACE, valid_push) # 用经韧性结算的新距离替换旧余程。

## [param rank] 插值后按生命组件的整数单位结算。
static func _damage(rank: int) -> int:
	return roundi(CharacterSkillRoster.rank_value(200.0, 1800.0, rank))

## 返回 [param rank] 的击退格数；场地尺寸由实际命中点确定。
static func _cells(rank: int) -> float:
	return CharacterSkillRoster.rank_value(2.0, 3.5, rank)
